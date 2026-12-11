"""A closed CD case with a paper track list sliding out from behind it."""

from io import BytesIO
from PIL import Image
from PySide6.QtCore import QEasingCurve, QEvent, QPoint, QPointF, QRectF, Qt, QTimer, QVariantAnimation, Signal
from PySide6.QtGui import QColor, QFont, QFontInfo, QFontMetricsF, QPainter, QPainterPath, QPen, QPixmap, QRegion, QTransform
from PySide6.QtWidgets import QApplication, QGraphicsOpacityEffect, QLabel, QStyle, QStyledItemDelegate, QStyleOptionSlider, QStyleOptionViewItem, QTableWidget, QVBoxLayout, QWidget
from responsive import running_on_android, wrap_freely
from themes import CASE_SPEED_INSTANT, CONTROL_HEADROOM, NUMERIC_DEFAULTS, PANEL_SHADE, WELL_WALL_SHADE, button_paint_rect, control_face, control_offset, control_shadow, control_shadow_body, corner_radius, paint_control, shadow_color, surface_depth, ui_depth
from font_support import font_family_css
from shiboken6 import isValid
from case_shell import case_depth, case_edge, case_shadow, case_shadow_depth, paint_cd_case, fitted_case_rect
from case_geometry import CASE_WIDTH, CASE_HEIGHT
from scroll_shadows import paint_scroll_background
from color_rules import artwork_text_color, color_contrast, comfortable_color

PLAYING_ROLE = Qt.UserRole + 1
PORTRAIT_ASPECT_RATIO = 1.1
FLOATING_SHADOW_SHIFT = 25  # how far down the open case and track list shadows start, as if floating higher
FLOATING_SHADOW = QPointF(-FLOATING_SHADOW_SHIFT * 2 / 3, FLOATING_SHADOW_SHIFT)
ALBUM_TITLE_FONT_BOOST = 2


def lerp_rect(start, end, amount):
	return QRectF(*(first + (second - first) * amount for first, second in zip(start.getRect(), end.getRect())))


def artwork_palette(artwork, colors=8, minimum=.025):
	"""Extract cover colors by prominence, excluding transparent pixels."""
	if not artwork:
		return ()
	try:
		with Image.open(BytesIO(artwork)) as image:
			image.thumbnail((64, 64))
			rgba = image.convert('RGBA')
			data = rgba.get_flattened_data() if hasattr(rgba, 'get_flattened_data') else rgba.getdata()
			pixels = [pixel[:3] for pixel in data if pixel[3] >= 128]
		if not pixels:
			return ()
		sample = Image.new('RGB', (len(pixels), 1))
		sample.putdata(pixels)
		palette_image = sample.quantize(colors=colors, method=Image.Quantize.MEDIANCUT)
		palette = palette_image.getpalette()
		# Near-identical shades otherwise occupy most slots on photographic
		# covers; tiny lettering/noise can then become the only accent choice.
		groups = []
		for count, index in sorted(palette_image.getcolors(), reverse=True):
			rgb = palette[index * 3:index * 3 + 3]
			group = next((entry for entry in groups
						if sum((a - b) ** 2 for a, b in zip(entry[1], rgb)) < 32 ** 2), None)
			if group is None:
				groups.append([count, rgb])
			else:
				total = group[0] + count
				group[1] = [round((a * group[0] + b * count) / total) for a, b in zip(group[1], rgb)]
				group[0] = total
		return tuple(QColor(*rgb) for count, rgb in sorted(groups, key=lambda entry: entry[0], reverse=True)
					if count >= len(pixels) * minimum)
	except (OSError, ValueError, Image.DecompressionBombError):
		return ()


def readable_paper_text(background, preferred, palette=()):
	if palette:
		return artwork_text_color((background,), palette)
	if color_contrast(background, preferred) >= 4.5:
		return preferred
	return artwork_text_color((background,), (preferred,))


def first_row_content(table, option, index):
	room = getattr(table, 'edge_room', 0)
	if index.row() != 0 or not room:
		return option
	content = QStyleOptionViewItem(option)
	content.rect = option.rect.adjusted(0, room, 0, 0)
	return content


class TrackNumberDelegate(QStyledItemDelegate):
	def paint(self, painter, option, index):
		option = first_row_content(self.parent(), option, index)
		painter.save()
		painter.setRenderHint(QPainter.Antialiasing)
		painter.setRenderHint(QPainter.TextAntialiasing)
		table = self.parent()
		color = QColor(table.property('paperForegroundColor') or
					QApplication.instance().property('paperTextColor') or '#24383f')
		center = QRectF(option.rect).center()
		text = str(index.data(Qt.DisplayRole) or '')
		font = QFont(option.font)
		bounds = QFontMetricsF(font).tightBoundingRect(text)
		gap = line_gap(table)
		width, height = max(1, option.rect.width() - 2 * gap), max(1, option.rect.height() - 6)
		size = QFontInfo(font).pixelSize()
		while size > 1 and (bounds.width() > width or bounds.height() > height):
			factor = min(width / max(1, bounds.width()), height / max(1, bounds.height()))
			size = max(1, min(size - 1, int(size * factor)))
			font.setPixelSize(size)
			bounds = QFontMetricsF(font).tightBoundingRect(text)
		ratio = painter.device().devicePixelRatioF()
		origin = QPointF(round((option.rect.left() + gap - bounds.left()) * ratio) / ratio,
						round((center.y() - bounds.center().y()) * ratio) / ratio)
		center = bounds.translated(origin).center()
		painter.setFont(font)
		if option.state & QStyle.State_Selected:
			painter.setPen(QPen(color, 3))
			painter.setBrush(Qt.NoBrush)
			content_height = max(44, QFontMetricsF(option.font).height() + 12)
			radius = min(content_height / 2 - 3, option.rect.height() / 2 - 3,
						center.x() - option.rect.left() - 2,
						option.rect.right() - center.x() - 2)
			painter.drawEllipse(center, radius, radius)
		painter.setPen(color)
		if index.data(PLAYING_ROLE):
			triangle = QPainterPath()
			triangle.moveTo(center.x() - 3, center.y() - 5)
			triangle.lineTo(center.x() + 5, center.y())
			triangle.lineTo(center.x() - 3, center.y() + 5)
			triangle.closeSubpath()
			painter.setBrush(color)
			painter.setPen(QPen(color, 1.5, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
			painter.drawPath(triangle)
		else:
			painter.setPen(color)
			painter.drawText(origin, text)
		painter.restore()


class TrackTitleDelegate(QStyledItemDelegate):
	def paint(self, painter, option, index):
		table = self.parent()
		option = first_row_content(table, option, index)
		color = QColor(table.property('paperForegroundColor') or
					QApplication.instance().property('paperTextColor') or '#24383f')
		space = option.rect.adjusted(0, 0, -round(line_gap(table) / 2), 0)
		text = option.fontMetrics.elidedText(str(index.data(Qt.DisplayRole) or ''), Qt.ElideRight, space.width())
		painter.save()
		painter.setRenderHint(QPainter.TextAntialiasing)
		painter.setFont(option.font)
		painter.setPen(color)
		painter.drawText(space, Qt.AlignLeft | Qt.AlignVCenter, text)
		painter.restore()


def line_gap(table):
	return table.property('lineGap') or 0


class TrackTable(QTableWidget):
	edge_room = 0
	scrollbar_margins = None

	def __init__(self, *args):
		super().__init__(*args)
		self.model().rowsInserted.connect(self.fit_first_row)
		self.model().rowsRemoved.connect(self.fit_first_row)
		self.model().modelReset.connect(self.fit_first_row)

	def set_edges(self, left_wall, right_wall, room):
		self.edge_room = room
		style = f'QTableWidget {{ padding: 0px {right_wall}px 0px {left_wall}px; }}'
		if style != self.styleSheet():
			self.setStyleSheet(style)
		self.fit_first_row()
		self.fit_scrollbar_ends()

	def fit_first_row(self, *changed):
		if self.rowCount():
			height = self.verticalHeader().defaultSectionSize() + self.edge_room
			if self.rowHeight(0) != height:
				self.setRowHeight(0, height)

	def resizeEvent(self, event):
		super().resizeEvent(event)
		self.fit_scrollbar_ends()

	def fit_scrollbar_ends(self):
		bar = self.verticalScrollBar()
		style = bar.style()
		option = QStyleOptionSlider()
		bar.initStyleOption(option)
		groove = style.subControlRect(QStyle.CC_ScrollBar, option, QStyle.SC_ScrollBarGroove, bar)
		knobs = []
		for value in (bar.minimum(), bar.maximum()):
			option.sliderPosition = option.sliderValue = value
			handle = QRectF(style.subControlRect(QStyle.CC_ScrollBar, option, QStyle.SC_ScrollBarSlider, bar))
			knobs.append(handle.adjusted(0, 0, 0, -CONTROL_HEADROOM))
		visible_top = min(groove.top() + CONTROL_HEADROOM, control_face(knobs[0], widget=bar).top())
		visible_bottom = max(groove.bottom() - CONTROL_HEADROOM, knobs[1].bottom())
		offset = bar.mapTo(self, QPoint()).y()
		gap = line_gap(self)
		top = round(groove.top() + gap - (offset + visible_top))
		bottom = round(bar.height() - 1 - groove.bottom() + gap - (self.height() - offset - visible_bottom))
		margins = (top, groove.left(), bottom)
		if margins != self.scrollbar_margins:
			self.scrollbar_margins = margins
			bar.setStyleSheet('QScrollBar:vertical {{ margin: {0}px {1}px {2}px {1}px; }}'.format(*margins))

	def event(self, event):
		handled = super().event(event)
		if event.type() == QEvent.Paint and self.edge_room:
			painter = QPainter(self)
			paint_scroll_background(painter, self, self)
			painter.end()
		return handled


class AlbumTitle(QLabel):
	doubleClicked = Signal()

	def mouseDoubleClickEvent(self, event):
		if event.button() == Qt.LeftButton:
			self.doubleClicked.emit()
			event.accept()
		else:
			super().mouseDoubleClickEvent(event)


class CaseFront(QWidget):
	def __init__(self, parent):
		super().__init__(parent)
		self.pixmap = QPixmap()
		self.sheen_key = ''
		self.lighting_source = None
		self.casts_shadow = True
		self.flight_rect = None
		self.flight_angle = 0.0
		self.drawn_elsewhere = False
		self.setStyleSheet('background: transparent;')

	def image_rect(self):
		return self.flight_rect if self.flight_rect is not None else fitted_case_rect(self.rect())

	def visible_face(self):
		return visible_case_face(QRectF(self.rect()), self)

	def body_rect(self):
		"""The face together with the thickness it leans away from."""
		return fitted_case_rect(QRectF(self.rect())).united(self.visible_face())

	def paintEvent(self, event):
		if self.pixmap.isNull() or self.drawn_elsewhere:
			return
		painter = QPainter(self)
		painter.setRenderHint(QPainter.SmoothPixmapTransform)
		target = self.image_rect()
		lighting = None
		if self.lighting_source is not None and isValid(self.lighting_source):
			origin = self.mapFromGlobal(self.lighting_source.mapToGlobal(QPoint()))
			lighting = QRectF(self.lighting_source.rect()).translated(origin)
		paint_cd_case(painter, self, target, self.pixmap, self.sheen_key, self.flight_angle, lighting, self.casts_shadow)


def visible_case_face(rect, widget):
	"""Where the case face is drawn, in widget's coordinates: its depth lifts it above the fitted rect, and leans it
	sideways by where it sits in the window, so the thickness shows below and to one side."""
	case = fitted_case_rect(rect)
	return case_edge(case.translated(-control_offset(widget, case, case_depth(case.width()))))


TRACK_LIST_GAP = 12
# Below the roomy width, the room beside the case and track list goes to the track list, down to this share at the cramped width.
ROOMY_LANDSCAPE_WIDTH = 1000
CRAMPED_LANDSCAPE_WIDTH = 620
CRAMPED_SIDE_ROOM = .1
# With room for fewer track rows than this beside or below the case, the track list covers the case and takes all the room.
MIN_VISIBLE_TRACKS = 4
PORTRAIT_SIDE_ROOM = 16
MIN_TRACK_LIST_WIDTH = 230
COVERED_PAPER_MARGIN = 8
PAPER_FADE_STEP_MS = 33
REVEAL_MS = 420
CASE_FLIGHT_MS = 440
PAPER_DELAY_MS = 100
FLIGHT_MS = PAPER_DELAY_MS + REVEAL_MS
PAPER_FADE_SPEED = 4
FLIGHT_FADE_START = .6
REPAINT_SLACK = 2


def scaled_rect(rect, factor, center):
	return QRectF(center + (rect.topLeft() - center) * factor, rect.size() * factor)


def case_duration(ms):
	normal = NUMERIC_DEFAULTS['case_speed']
	speed = QApplication.instance().property('caseSpeed') or normal
	if speed >= CASE_SPEED_INSTANT:
		return 0
	scale = normal / speed if speed <= normal else (CASE_SPEED_INSTANT - speed) / (CASE_SPEED_INSTANT - normal)
	return round(ms * scale)
REVEAL_EASING = QEasingCurve(QEasingCurve.OutCubic)
GLIDE_EASING = QEasingCurve(QEasingCurve.BezierSpline)
GLIDE_EASING.addCubicBezierSegment(QPointF(.2, 0), QPointF(0, 1), QPointF(1, 1))


TITLE_BAND_GAP = -3.4  # space above and below the album name, measured from the border thickness
TRACK_SCROLLBAR_GAP = 1


def track_list_border():
	return 8 if running_on_android() else 13


class TrackListBackground(QWidget):
	def face(self):
		return control_face(button_paint_rect(self), widget=self)

	def shadow(self, shadow_offset):
		rect = button_paint_rect(self)
		face = self.face()
		offset = control_offset(self, rect, ui_depth())
		radius = corner_radius(12, face.width(), face.height())
		return control_shadow_body(face.width(), face.height(), radius, offset.x(), offset.y(),
								shadow_offset.x(), shadow_offset.y()).translated(face.topLeft())

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		background = QColor(self.property('paperBackgroundColor') or '#f2efdf')
		# The border and thickness use the panel shade the file browser would have in the opened album's theme.
		background_of_theme = self.property('paperThemeBackground') or QApplication.instance().property('themeBackground')
		border = QColor(background_of_theme or '#393939')
		face = paint_control(painter, self, button_paint_rect(self), border, shadow=False)
		width = track_list_border()
		outer = corner_radius(12, face.width(), face.height())
		radius = max(outer - width, outer * .5)
		painter.setPen(Qt.NoPen)
		painter.setBrush(background)
		paper = face.adjusted(width, width, -width, -width)
		title = self.findChild(QLabel, 'bookletAlbumTitle')
		if title is not None and not title.isHidden():
			# The album name sits on the border, centered in its own band above the paper.
			band = title.geometry()
			paper.setTop(band.bottom() + 1 + band.top() - face.top())
		painter.setBrush(border.darker(WELL_WALL_SHADE))
		painter.drawRoundedRect(paper, radius, radius)
		rim = QPainterPath()
		rim.addRoundedRect(paper, radius, radius)
		painter.setClipPath(rim)
		painter.setBrush(background)
		painter.drawRoundedRect(paper.translated(QPointF(self.well_offset)), radius, radius)

	def current_well_offset(self):
		offset = control_offset(self, QRectF(self.rect()), surface_depth())
		return QPoint(round(offset.x()), round(offset.y()))


class AlbumPresentation(QWidget):
	dismissed = Signal()

	def __init__(self):
		super().__init__()
		self.setObjectName('albumPresentation')
		self.setStyleSheet('QWidget#albumPresentation { background: transparent; }')
		self.setMinimumSize(160, 180)
		self.progress = 1.0
		self.flight = 1.0
		self.flight_origin = None
		self.flight_angle = 0.0
		self.flight_layer = None
		self.paper_background = None
		self.paper_palette = ()
		self.artwork_text_color = None
		self.paper_button_color = None
		self.paper_background_accent_color = None
		self.paper_theme_background = None
		self.uses_global_text = True
		self.paper_fade = QVariantAnimation(self)
		self.paper_fade.setStartValue(0.0)
		self.paper_fade.setEndValue(1.0)
		self.paper_fade.valueChanged.connect(self.advance_paper_fade)
		self.paper_fade_states = None
		self.paper_fade_frame = 0
		self.booklet = TrackListBackground(self)
		self.booklet.well_offset = QPoint()
		self.booklet.setObjectName('booklet')
		self.booklet_style = '''
            QWidget#booklet { background: transparent; border: none; }
            QWidget#booklet QTableWidget { background: transparent; color: #24383f; selection-background-color: transparent;
                alternate-background-color: transparent; border: none; }
            QWidget#booklet QHeaderView::section { background: #dedfd2; color: #24383f; padding: 5px; }
            QWidget#booklet QTableWidget::item { padding: 4px; }
            QWidget#booklet QTableWidget::item:selected { background: transparent; color: #24383f; }
            QWidget#booklet QScrollBar { background: transparent; }
            QWidget#booklet QAbstractScrollArea::corner { background: transparent; }
        '''
		self.update_theme()
		layout = QVBoxLayout(self.booklet)
		layout.setContentsMargins(16, 16, 16, 14)
		layout.setSpacing(7)
		self.album_title = AlbumTitle()
		self.album_title.setObjectName('bookletAlbumTitle')
		self.album_title.setAlignment(Qt.AlignCenter)
		self.album_title.setTextFormat(Qt.PlainText)
		self.album_title.setWordWrap(True)
		wrap_freely(self.album_title)
		self.album_title.hide()
		layout.addWidget(self.album_title)
		self.table = TrackTable(0, 2)
		self.table.setItemDelegateForColumn(0, TrackNumberDelegate(self.table))
		self.table.setItemDelegateForColumn(1, TrackTitleDelegate(self.table))
		self.table.setAccessibleName('Paper album track list')
		self.table.verticalHeader().setDefaultSectionSize(max(42, self.table.fontMetrics().height() + 10))
		layout.addWidget(self.table, 1)
		self.table.model().dataChanged.connect(self.fit_number_column)
		self.table.model().rowsRemoved.connect(self.fit_number_column)
		for change in (self.table.model().rowsInserted, self.table.model().rowsRemoved, self.table.model().modelReset):
			change.connect(self.arrange_later)
		self.paper_opacity = QGraphicsOpacityEffect(self.booklet)
		self.paper_opacity.setOpacity(1)
		self.booklet.setGraphicsEffect(self.paper_opacity)
		self.front = CaseFront(self)
		self.front.casts_shadow = False
		self.animation = QVariantAnimation(self)
		self.animation.setStartValue(0.0)
		self.animation.setEndValue(1.0)
		self.animation.valueChanged.connect(self.advance)
		self.animation.finished.connect(self.finish)
		self.portrait_mix = None
		self.tracks_overflow = {}
		self.case_covered = {}
		self.side_room = PORTRAIT_SIDE_ROOM
		self.covering_case = False
		self.portrait_target = None
		self.paper_face_insets = (0.0, 0.0)
		self.paper_face_top = 0.0
		self.paper_face_bottom = 0.0
		self.layout_animation = QVariantAnimation(self)
		self.layout_animation.setDuration(350)
		self.layout_animation.setEasingCurve(QEasingCurve.InOutCubic)
		self.layout_animation.valueChanged.connect(self.advance_layout)
		self.update_theme()

	def reveal(self, front, origin=None, angle=0.0, layer=None):
		self.animation.stop()
		self.flight_origin = origin
		self.flight_layer = layer if origin is not None else None
		self.flight_angle = angle
		self.animation.setDuration(case_duration(FLIGHT_MS if origin is not None else REVEAL_MS))
		self.front.pixmap = front
		self.advance(0.0)
		self.front.raise_()
		if self.animation.duration():
			self.animation.start()
		else:
			self.finish()

	def advance(self, time):
		time = float(time)
		if self.flight_origin is None:
			self.flight = 1.0
			self.progress = REVEAL_EASING.valueForProgress(time)
		else:
			elapsed = time * FLIGHT_MS
			self.flight = GLIDE_EASING.valueForProgress(min(1.0, elapsed / CASE_FLIGHT_MS))
			self.progress = REVEAL_EASING.valueForProgress(max(0.0, elapsed - PAPER_DELAY_MS) / REVEAL_MS)
		self.paper_opacity.setOpacity(min(1.0, self.progress * PAPER_FADE_SPEED))
		self.arrange()

	def finish(self):
		self.advance(1.0)
		self.flight_origin = None

	def drop_flight_layer(self):
		layer, self.flight_layer = self.flight_layer, None
		self.front.drawn_elsewhere = False
		if layer is not None:
			layer.hide()
		return layer

	def advance_layout(self, amount):
		self.portrait_mix = float(amount)
		self.arrange()

	def set_album_title(self, title):
		self.album_title.setText(title)
		self.album_title.setVisible(bool(title))
		self.arrange()

	def set_artwork(self, artwork, theme_colors=None, fade_ms=0):
		self.paper_fade.stop()
		start = self.paper_state()
		self.paper_palette = tuple(comfortable_color(color) for color in artwork_palette(artwork))
		paper = theme_colors.get('paperBackgroundColor') if theme_colors else None
		text_color = (theme_colors.get('paperTextColor') or theme_colors.get('textColor')) if theme_colors else None
		color = QColor(text_color) if text_color else QColor()
		target = {
			'paper_background': QColor(paper) if paper else (self.paper_palette[0] if self.paper_palette else None),
			'artwork_text_color': color if color.isValid() else None,
			'paper_button_color': theme_colors.get('themeAccent') if theme_colors else None,
			'paper_background_accent_color': theme_colors.get('themeBackgroundAccent') if theme_colors else None,
			'paper_theme_background': theme_colors.get('themeBackground') if theme_colors else None,
		}
		if fade_ms > 0 and self.isVisible() and start['paper_background'] is not None and target['paper_background'] is not None:
			self.paper_fade_states = start, target
			self.paper_fade_frame = -PAPER_FADE_STEP_MS
			self.paper_fade.setDuration(fade_ms)
			self.paper_fade.start()
		else:
			self.apply_paper_state(target)

	def paper_state(self):
		return {key: getattr(self, key) for key in ('paper_background', 'artwork_text_color', 'paper_button_color',
													'paper_background_accent_color', 'paper_theme_background')}

	def apply_paper_state(self, state):
		for key, value in state.items():
			setattr(self, key, value)
		self.uses_global_text = self.artwork_text_color is None and self.paper_background is None
		self.update_theme()

	def advance_paper_fade(self, amount):
		amount = float(amount)
		elapsed = self.paper_fade.currentTime()
		if amount < 1 and elapsed - self.paper_fade_frame < PAPER_FADE_STEP_MS:
			return
		self.paper_fade_frame = elapsed
		start, target = self.paper_fade_states
		state = {}
		for key, end in target.items():
			begin = start[key]
			first, second = QColor(begin) if begin else QColor(), QColor(end) if end else QColor()
			if amount < 1 and first.isValid() and second.isValid():
				mixed = QColor(*(round(a + (b - a) * amount) for a, b in zip(first.getRgb()[:3], second.getRgb()[:3])))
				state[key] = mixed if isinstance(end, QColor) else mixed.name()
			else:
				state[key] = end if amount >= 1 or not begin else begin
		self.apply_paper_state(state)

	def update_theme(self):
		app = QApplication.instance()
		families = font_family_css(str(app.property('trackListFamily') or app.font().family()))
		background = self.paper_background or QColor('#f2efdf')
		# Paper in the album's own background is part of the album view, so it takes the darker base.
		darkened = bool(self.paper_theme_background) and QColor(self.paper_theme_background) == background
		if darkened:
			background = background.darker(PANEL_SHADE)
		preferred = self.artwork_text_color or QColor(app.property('paperTextColor') or '#24383f')
		foreground = (preferred if self.artwork_text_color is not None or self.paper_background is None
					else readable_paper_text(background, preferred, self.paper_palette))
		if darkened:
			# Text picked for the lighter background stays readable on the darker paper.
			foreground = readable_paper_text(background, foreground)
		style = self.booklet_style.replace('#f2efdf', background.name()).replace('#24383f', foreground.name())
		if self.paper_background is not None:
			style = style.replace('#dedfd2', background.name())
		size = app.property('trackListFontSize') or NUMERIC_DEFAULTS['track_list_font_size']
		style += f'QTableWidget {{ font-family: {families}; font-size: {size}px; font-weight: normal; font-style: normal; }}'
		style += (f'QLabel#bookletAlbumTitle {{ font-family: {families}; font-size: {size + ALBUM_TITLE_FONT_BOOST}px; '
				f'font-weight: normal; font-style: normal; color: {foreground.name()}; background: transparent; }}')
		self.booklet.setStyleSheet(style)
		self.booklet.setProperty('paperBackgroundColor', background.name())
		self.booklet.setProperty('paperThemeBackground', self.paper_theme_background)
		self.booklet.update()
		if hasattr(self, 'table'):
			self.table.setProperty('paperBackgroundColor', background.name())
			self.table.setProperty('paperForegroundColor', foreground.name())
			self.table.setProperty('paperButtonColor', self.paper_button_color)
			self.table.setProperty('paperBackgroundAccentColor', self.paper_background_accent_color)
			self.table.viewport().update()
			self.table.verticalScrollBar().update()
			self.table.horizontalScrollBar().update()
			row_height = max(44, self.table.fontMetrics().height() + 12)
			spacing = app.property('trackListVerticalSpacing') or 0
			metrics = QFontMetricsF(self.table.font())
			minimum = max(20, int(metrics.tightBoundingRect('AgjÉ0123456789').height()) + 8)
			self.table.verticalHeader().setMinimumSectionSize(minimum)
			self.table.verticalHeader().setDefaultSectionSize(max(minimum, row_height + spacing))
			gap = round(self.table.verticalHeader().defaultSectionSize() - metrics.capHeight())
			self.table.setProperty('lineGap', gap)
			self.fit_number_column()
		if hasattr(self, 'front'):
			self.arrange()

	def fit_number_column(self, *changed):
		metrics = QFontMetricsF(self.table.font())
		numbers = [item.text() for item in (self.table.item(row, 0) for row in range(self.table.rowCount())) if item]
		number_width = max((metrics.tightBoundingRect(number).width() for number in numbers), default=0)
		gap = line_gap(self.table)
		self.table.setColumnWidth(0, round(gap + number_width + gap))

	def hideEvent(self, event):
		if self.paper_fade.state() == QVariantAnimation.Running:
			self.paper_fade.stop()
			self.apply_paper_state(self.paper_fade_states[1])
		self.animation.stop()
		self.layout_animation.stop()
		self.finish()
		super().hideEvent(event)

	def resizeEvent(self, event):
		super().resizeEvent(event)
		self.arrange()

	def mouseReleaseEvent(self, event):
		point = event.position().toPoint()
		if event.button() == Qt.LeftButton:
			case = self.front.flight_rect if self.front.flight_rect is not None else QRectF(self.front.geometry())
			if not (case.contains(point) or self.booklet.geometry().contains(point)):
				self.dismissed.emit()
			event.accept()
		else:
			super().mouseReleaseEvent(event)

	def layout_rects(self, portrait, progress=None):
		progress = self.progress if progress is None else progress
		width = max(1, min(self.width() - 20, 1200))
		available_height = max(1, self.height() - 16)
		lift = 1.0 if self.flight_origin is not None else self.progress
		scale = .94 + .06 * lift
		if portrait:
			case_width = min(self.width() - 2 * self.side_room, available_height * .52 * CASE_WIDTH / CASE_HEIGHT, 640)
			case_height = case_width * CASE_HEIGHT / CASE_WIDTH
			left = (self.width() - case_width) / 2
			top = 8
			# Line the track list's front face up with the case face above it, one gap below the case's thickness.
			case_face = visible_case_face(QRectF(left, top - 4 * lift, case_width, case_height), self)
			paper_left = case_face.left() - self.paper_face_insets[0]
			paper_width = case_face.width() + sum(self.paper_face_insets)
			finish = case_face.bottom() + case_depth(case_face.width()) + TRACK_LIST_GAP - self.paper_face_top
			case_tall = case_face.height() + self.paper_face_top + self.paper_face_bottom
			fitted = max(case_tall, self.fitted_paper_height())
			room = top + available_height - 4 - finish
			self.tracks_overflow[portrait] = self.fitted_paper_height() > room
			paper_height = max(1, min(room, fitted))
			front_rect = QRectF(0, 0, case_width * scale, case_height * scale)
			front_rect.moveCenter(QRectF(left, top, case_width, case_height).center())
			start = finish - paper_height - 28
			paper_y = start + (finish - start) * progress
			paper_rect = QRectF(paper_left, paper_y, paper_width, paper_height)
		else:
			case_width = min(width * .55, available_height * CASE_WIDTH / CASE_HEIGHT, 640)
			case_height = case_width * CASE_HEIGHT / CASE_WIDTH
			paper_width = min(width - case_width + 8, case_width * .9)
			# The track list spans the full height of the case face beside it.
			case_top = 8 + (available_height - case_height) / 2
			case_face = visible_case_face(QRectF(0, case_top - 4 * lift, case_width, case_height), self)
			def faces_width():
				return (case_face.right() + TRACK_LIST_GAP - self.paper_face_insets[0] + paper_width
						- self.paper_face_insets[1] - case_face.left())
			cramped = (ROOMY_LANDSCAPE_WIDTH - self.width()) / (ROOMY_LANDSCAPE_WIDTH - CRAMPED_LANDSCAPE_WIDTH)
			cramped = max(0.0, min(1.0, cramped))
			paper_width += max(0.0, self.width() - faces_width()) * cramped * (1 - CRAMPED_SIDE_ROOM)
			# Center the case face and the track list face together, so both sides get the same room.
			faces_width = faces_width()
			left = (self.width() - faces_width) / 2 - case_face.left()
			case_face.translate(left, 0)
			top = case_face.top() - self.paper_face_top
			paper_height = case_face.height() + self.paper_face_top + self.paper_face_bottom
			self.tracks_overflow[portrait] = self.fitted_paper_height() > paper_height
			front_rect = QRectF(0, 0, case_width * scale, case_height * scale)
			front_rect.moveCenter(QRectF(left, case_top, case_width, case_height).center())
			finish = case_face.right() + TRACK_LIST_GAP - self.paper_face_insets[0]
			start = finish - paper_width - 16
			paper_x = start + (finish - start) * progress
			paper_rect = QRectF(paper_x, top, paper_width, paper_height)
		covered = self.tracks_cramped(paper_width, room if portrait else paper_height)
		self.case_covered[portrait] = covered
		paper_rect = self.scaled_paper(paper_rect, scale, front_rect.center()).translated(0, 6 * (1 - lift))
		paper_width, paper_height = paper_rect.width(), paper_rect.height()
		front_rect.translate(0, 6 * (1 - lift) - 4 * lift)
		extent = paper_rect.height() if portrait else paper_rect.width()
		# Hide the paper only where it is still tucked under the visible case, not under the case's margins.
		case_face = visible_case_face(front_rect, self)
		edge = (case_face.bottom() + case_depth(case_face.width()) - paper_rect.y() if portrait else case_face.right() - paper_rect.x())
		cut = max(0, min(extent, edge))
		visible = (QRectF(0, cut, paper_width, paper_height - cut) if portrait else
				QRectF(cut, 0, paper_width - cut, paper_height))
		if covered:
			paper_rect = QRectF(self.rect()).adjusted(COVERED_PAPER_MARGIN, COVERED_PAPER_MARGIN,
													-COVERED_PAPER_MARGIN, -COVERED_PAPER_MARGIN)
			visible = QRectF(0, 0, paper_rect.width(), paper_rect.height())
			self.tracks_overflow[portrait] = self.fitted_paper_height() > paper_rect.height()
		return front_rect, paper_rect, visible

	def tracks_cramped(self, width, height):
		header = self.table.verticalHeader()
		rows = max(1, min(MIN_VISIBLE_TRACKS, self.table.rowCount()))
		chrome = self.fitted_paper_height() - header.length()
		return width < MIN_TRACK_LIST_WIDTH or height - chrome < rows * header.defaultSectionSize()

	def fitted_paper_height(self):
		layout = self.booklet.layout()
		margins = layout.contentsMargins()
		height = (margins.top() + margins.bottom() + 2 * self.table.frameWidth()
				+ self.table.verticalHeader().length())
		if not self.album_title.isHidden():
			title_width = self.booklet.width() - margins.left() - margins.right()
			height += self.album_title.heightForWidth(title_width) + layout.spacing()
		return height

	def scaled_paper(self, rect, factor, center):
		frame = 1 - factor
		left, right = self.paper_face_insets
		scaled = scaled_rect(rect, factor, center)
		return scaled.adjusted(-frame * left, -frame * self.paper_face_top, frame * right, frame * self.paper_face_bottom)

	def tucked_paper_rect(self):
		landscape, portrait = (self.layout_rects(portrait, 0.0)[1] for portrait in (False, True))
		return lerp_rect(landscape, portrait, self.portrait_mix or 0.0)

	def visible_faces(self):
		"""The case face and the track list face, in this widget's coordinates."""
		case = self.front.visible_face().translated(self.front.pos())
		paper = control_face(button_paint_rect(self.booklet), widget=self.booklet).translated(self.booklet.pos())
		return case, paper

	def paintEvent(self, event):
		# The open case and track list float high, so their shadows fall farther away than the controls' do.
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		painter.setPen(Qt.NoPen)
		color = shadow_color()
		case = QPainterPath()
		if not self.front.pixmap.isNull() and not self.front.drawn_elsewhere:
			case_rect = self.front.image_rect()
			case = case_shadow(self.front, case_rect, control_shadow(case_shadow_depth(case_rect.width())))
			center = case_rect.center()
			turn = QTransform().translate(center.x(), center.y()).rotate(self.front.flight_angle).translate(-center.x(), -center.y())
			case = turn.map(case).translated(QPointF(self.front.pos()) + FLOATING_SHADOW * self.flight)
			painter.fillPath(case, color)
		if self.booklet.isVisible():
			# One shadow: where the two overlap it is not darkened twice.
			paper = self.booklet.shadow(control_shadow()).translated(QPointF(self.booklet.pos()) + FLOATING_SHADOW)
			painter.setOpacity(self.paper_opacity.opacity())
			painter.fillPath(paper.subtracted(case), color)

	def show_scroll_bar_when_resting_overflows(self):
		if running_on_android():
			return
		resting = bool(self.portrait_target)
		if resting not in self.tracks_overflow:
			self.layout_rects(resting)
		policy = Qt.ScrollBarAsNeeded if self.tracks_overflow[resting] else Qt.ScrollBarAlwaysOff
		if self.table.verticalScrollBarPolicy() != policy:
			self.table.setVerticalScrollBarPolicy(policy)

	def arrange_later(self, *changed):
		QTimer.singleShot(0, self, self.arrange)

	def arrange(self):
		window = self.window().frameGeometry()
		target = float(window.width() < window.height() * PORTRAIT_ASPECT_RATIO)
		if self.portrait_mix is None or not self.isVisible():
			self.layout_animation.stop()
			self.portrait_mix = self.portrait_target = target
		elif target != self.portrait_target:
			self.portrait_target = target
			self.layout_animation.stop()
			self.layout_animation.setStartValue(self.portrait_mix)
			self.layout_animation.setEndValue(target)
			self.layout_animation.start()
		if self.portrait_mix in (0, 1):
			front_rect, paper_rect, visible = self.layout_rects(bool(self.portrait_mix))
		else:
			front_rect, paper_rect, visible = (lerp_rect(start, end, self.portrait_mix) for start, end in
											zip(self.layout_rects(False), self.layout_rects(True)))
		self.show_scroll_bar_when_resting_overflows()
		covered = self.case_covered.get(bool(round(self.portrait_mix)), False)
		if covered != self.covering_case:
			self.covering_case = covered
			if covered:
				self.booklet.stackUnder(self.front)
				self.front.stackUnder(self.booklet)
			else:
				self.booklet.stackUnder(self.front)
		if self.flight_origin is not None and self.flight < 1:
			landing = fitted_case_rect(QRectF(front_rect.toRect()))
			self.front.setGeometry(self.rect())
			origin = self.flight_origin.translated(QPointF(self.mapFromGlobal(QPoint())))
			self.front.flight_rect = lerp_rect(origin, landing, self.flight)
			self.front.flight_angle = self.flight_angle * (1 - self.flight)
			self.front.setAttribute(Qt.WA_TransparentForMouseEvents, True)
			if not covered:
				growth = min(1.0, self.front.flight_rect.width() / landing.width())
				paper_rect = self.scaled_paper(paper_rect, growth, landing.center()).translated(self.front.flight_rect.center() - landing.center())
			if self.flight_layer is not None:
				self.front.drawn_elsewhere = True
				self.flight_layer.place(self.front.pixmap, self.front.sheen_key, self.front.lighting_source,
					self.front.flight_rect.translated(QPointF(self.mapToGlobal(QPoint()))), self.front.flight_angle, self.flight)
		else:
			if self.flight_layer is not None:
				self.drop_flight_layer().release()
			self.front.setGeometry(front_rect.toRect())
			self.front.flight_rect = None
			self.front.flight_angle = 0.0
			self.front.setAttribute(Qt.WA_TransparentForMouseEvents, False)
		self.booklet.setGeometry(paper_rect.toRect())
		self.booklet.setVisible(self.progress > 0 and not visible.isEmpty())
		face = control_face(button_paint_rect(self.booklet), widget=self.booklet)
		self.paper_face_insets = (face.left(), self.booklet.width() - face.right())
		self.paper_face_top = face.top()
		self.paper_face_bottom = self.booklet.height() - face.bottom()
		border = track_list_border()
		self.booklet.well_offset = self.booklet.current_well_offset()
		wall_x, wall_y = self.booklet.well_offset.x(), self.booklet.well_offset.y()
		left_wall, right_wall = max(wall_x, 0), max(-wall_x, 0)
		titled = not self.album_title.isHidden()
		layout = self.booklet.layout()
		# With a title, the band above the paper is the border plus a gap on each side of the name.
		layout.setSpacing(round(border + TITLE_BAND_GAP + wall_y) if titled else 0)
		left = round(face.left() + border)
		content_width = round(face.width() - 2 * border - TRACK_SCROLLBAR_GAP)
		layout.setContentsMargins(
			left, round(face.top() + border + (TITLE_BAND_GAP if titled else wall_y)),
			self.booklet.width() - left - content_width, round(self.booklet.height() - face.bottom() + border))
		# The table hugs the right edge for its scrollbar; the title keeps an equal gap so it centers on the paper.
		self.album_title.setContentsMargins(TRACK_SCROLLBAR_GAP, 0, 0, 0)
		self.table.set_edges(left_wall, right_wall, round(line_gap(self.table) / 2))
		self.booklet.update()
		# The track list slides out from behind the case, which is drawn over it, so it is never cut off.
		self.booklet.clearMask()
		self.front.update()
		self.update()


def flying_case_bounds(rect, angle):
	center = rect.center()
	turn = QTransform().translate(center.x(), center.y()).rotate(angle).translate(-center.x(), -center.y())
	margin = FLOATING_SHADOW_SHIFT + case_depth(rect.width()) + case_shadow_depth(rect.width()) + REPAINT_SLACK
	return turn.mapRect(rect).adjusted(-margin, -margin, margin, margin)


def paint_flying_case(painter, widget, rect, pixmap, key, angle, floating, lighting_source):
	center = rect.center()
	turn = QTransform().translate(center.x(), center.y()).rotate(angle).translate(-center.x(), -center.y())
	shadow = case_shadow(widget, rect, control_shadow(case_shadow_depth(rect.width())))
	painter.setPen(Qt.NoPen)
	painter.fillPath(turn.map(shadow).translated(FLOATING_SHADOW * floating), shadow_color())
	lighting = None
	if lighting_source is not None and isValid(lighting_source):
		lighting = QRectF(lighting_source.rect()).translated(QPointF(widget.mapFromGlobal(lighting_source.mapToGlobal(QPoint()))))
	paint_cd_case(painter, widget, rect, pixmap, key, angle, lighting, False)


class CaseLayer(QWidget):
	def __init__(self, parent, covered):
		super().__init__(parent)
		self.setAttribute(Qt.WA_TransparentForMouseEvents)
		self.covered = covered
		self.pixmap = QPixmap()
		self.key = ''
		self.lighting_source = None
		self.rect_on_screen = QRectF()
		self.angle = 0.0
		self.floating = 0.0
		self.painted = QRectF()
		self.hide()

	def place(self, pixmap, key, lighting_source, rect_on_screen, angle, floating):
		self.pixmap, self.key, self.lighting_source = pixmap, key, lighting_source
		self.rect_on_screen, self.angle, self.floating = QRectF(rect_on_screen), angle, floating
		self.covered.flight_hidden = True
		self.covered.update()
		if self.geometry() != self.parentWidget().rect():
			self.setGeometry(self.parentWidget().rect())
		if not self.isVisible():
			self.show()
			self.raise_()
		painted = flying_case_bounds(self.rect_on_screen.translated(QPointF(self.mapFromGlobal(QPoint()))), self.angle)
		self.update(self.painted.united(painted).toAlignedRect())
		self.painted = painted

	def release(self):
		self.hide()
		self.painted = QRectF()
		self.covered.flight_hidden = False
		self.covered.update()

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		painter.setRenderHint(QPainter.SmoothPixmapTransform)
		rect = self.rect_on_screen.translated(QPointF(self.mapFromGlobal(QPoint())))
		paint_flying_case(painter, self, rect, self.pixmap, self.key, self.angle, self.floating, self.lighting_source)


class CaseFlight(QWidget):
	landed = Signal()

	def __init__(self, parent, pixmap, key, lighting_source, start, start_angle, end, end_angle,
				paper=None, paper_rect=None, tucked_rect=None, paper_opacity=1.0, paper_out=0.0, start_opacity=1.0, end_opacity=1.0):
		super().__init__(parent)
		self.setAttribute(Qt.WA_TransparentForMouseEvents)
		self.setGeometry(parent.rect())
		self.pixmap = pixmap
		self.key = key
		self.lighting_source = lighting_source
		self.start, self.end = QRectF(start), QRectF(end)
		self.start_angle, self.end_angle = start_angle, end_angle
		self.start_opacity, self.end_opacity = start_opacity, end_opacity
		self.into_now_playing = False
		self.behind = None
		self.painted = QRectF()
		self.paper, self.paper_opacity = paper, paper_opacity
		self.paper_rect, self.tucked_rect = paper_rect, tucked_rect
		self.paper_ms = REVEAL_MS * paper_out if paper is not None else 0.0
		self.case_delay_ms = max(0.0, self.paper_ms + PAPER_DELAY_MS - CASE_FLIGHT_MS)
		self.elapsed = 0.0
		self.animation = QVariantAnimation(self)
		self.animation.setDuration(case_duration(self.case_delay_ms + CASE_FLIGHT_MS))
		self.animation.setStartValue(0.0)
		self.animation.setEndValue(self.case_delay_ms + CASE_FLIGHT_MS)
		self.animation.valueChanged.connect(self.advance)
		self.animation.finished.connect(self.land)
		self.show()
		self.raise_()
		if self.animation.duration():
			self.animation.start()
		else:
			QTimer.singleShot(0, self.land)

	def advance(self, elapsed):
		self.elapsed = float(elapsed)
		painted = self.painted_bounds()
		self.update(self.painted.united(painted).toAlignedRect())
		self.painted = painted

	def paper_on_screen(self, case):
		growth = min(1.0, case.width() / self.start.width())
		paper = scaled_rect(lerp_rect(self.tucked_rect, self.paper_rect, self.paper_out()), growth, self.start.center())
		return paper.translated(case.center() - self.start.center())

	def painted_bounds(self):
		origin = QPointF(self.mapFromGlobal(QPoint()))
		case = self.case_on_screen()
		bounds = flying_case_bounds(case.translated(origin), self.angle())
		if self.paper_out() > 0:
			bounds = bounds.united(self.paper_on_screen(case).translated(origin))
		return bounds

	def flight(self):
		return GLIDE_EASING.valueForProgress(min(1.0, max(0.0, self.elapsed - self.case_delay_ms) / CASE_FLIGHT_MS))

	def paper_out(self):
		if not self.paper_ms:
			return 0.0
		return 1 - REVEAL_EASING.valueForProgress(min(1.0, self.elapsed / self.paper_ms))

	def case_on_screen(self):
		return lerp_rect(self.start, self.end, self.flight())

	def angle(self):
		return self.start_angle + (self.end_angle - self.start_angle) * self.flight()

	def case_opacity(self):
		flight = self.flight()
		fade_span = 1 - FLIGHT_FADE_START
		fade_in = min(1.0, flight / fade_span)
		fade_out = max(0.0, flight - FLIGHT_FADE_START) / fade_span
		return (self.start_opacity + (1 - self.start_opacity) * fade_in) * (1 + (self.end_opacity - 1) * fade_out)

	def land(self):
		self.landed.emit()
		self.deleteLater()

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		origin = QPointF(self.mapFromGlobal(QPoint()))
		case = self.case_on_screen()
		rect = case.translated(origin)
		if self.behind is not None:
			shown = QRegion(self.rect())
			for hidden in self.behind():
				shown -= QRegion(QRectF(hidden).translated(origin).toAlignedRect())
			painter.setClipRegion(shown)
		out = self.paper_out()
		if out > 0:
			paper = self.paper_on_screen(case).translated(origin)
			painter.setRenderHint(QPainter.SmoothPixmapTransform)
			painter.setOpacity(self.paper_opacity * min(1.0, out * PAPER_FADE_SPEED))
			painter.drawPixmap(paper, self.paper, QRectF(self.paper.rect()))
		painter.setOpacity(self.case_opacity())
		paint_flying_case(painter, self, rect, self.pixmap, self.key, self.angle(), 1 - self.flight(), self.lighting_source)
