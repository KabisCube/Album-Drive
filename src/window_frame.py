"""Album Drive's own window frame: a raised band in the file browser's shade around every edge,
widening into the title bar at the top, with title bar buttons drawn like the app's own.

Each window gets a FrameBackdrop behind its content (containers over it must not paint a background), a TitleBar child across its top and a frameless system window.
Windows keeps native resizing, snapping, the shadow and the rounded corners: WM_NCCALCSIZE
drops the system caption and WM_NCHITTEST tells Windows where the edges and the drag area are.
Linux hands moves and resizes to the window manager. The system frame can be chosen instead.
"""

import ctypes as ct
from ctypes import wintypes as wt
from functools import lru_cache
import sys
from weakref import WeakSet, WeakValueDictionary

from PySide6.QtCore import QAbstractNativeEventFilter, QEvent, QObject, Signal, QPoint, QPointF, QRect, QRectF, QSize, QSizeF, Qt
from PySide6.QtGui import QColor, QIcon, QPainter, QPainterPath, QPen, QPixmap
from PySide6.QtWidgets import (QAbstractButton, QAbstractSlider, QApplication, QComboBox, QDialog, QHBoxLayout, QLabel,
								QWidget)

from responsive import running_on_android
from button_sounds import play_button_sound
from themes import (BUILDING_GRAY, CONTROL_HEADROOM, PANEL_SHADE, SURFACE_MAX_DEPTH, control_body, control_offset, control_shadow,
					control_shadow_body, corner_radius, has_dark_base, shadow_color, surface_depth, ui_depth)

SYSTEM_FRAME_KEY = 'system_window_frame'
SYSTEM_FRAME_DEFAULT = False
CUSTOM_FRAME_PLATFORMS = ('windows', 'xcb', 'wayland')

# Frame and title bar layout
FRAME_BAND = 8
FRAME_ROUNDING = 8
CIRCLE_HANDLE = .5523  # cubic handle length that draws a quarter circle
TITLE_PANEL_PADDING = 5
TITLE_TEXT_INDENT = 12
TITLE_BUTTON_SPACING = 2
TITLE_BUTTON_FACE = QSize(30, 18)
TITLE_BUTTON_MAX_DEPTH = 4
TITLE_BUTTON_ROOM = TITLE_BUTTON_MAX_DEPTH  # space beside the face for its sideways depth
TITLE_CONTENT_GAP = 4
TITLE_ICON_SIZE = 12
TITLE_BAR_HEIGHT = 2 * TITLE_PANEL_PADDING + TITLE_BUTTON_FACE.height() + SURFACE_MAX_DEPTH
TITLE_BUTTON_FACE_GAP = 2 * TITLE_BUTTON_ROOM + TITLE_BUTTON_SPACING
TITLE_BUTTON_SIZE = QSize(TITLE_BUTTON_FACE.width() + 2 * TITLE_BUTTON_ROOM, TITLE_BAR_HEIGHT)
TITLE_CONTENT_OVERLAP = 8  # the windows' own top margins already give the content room below the bar
TITLE_BUTTON_ROUNDING = 8
ICON_CANVAS = 32
ICON_PIXEL_RATIO = 2
ICON_STROKE = 3.5
RESIZE_GRIP = 6

# Windows messages, styles and hit-test results
WM_NCCALCSIZE = 0x0083
WM_NCHITTEST = 0x0084
WM_NCLBUTTONDOWN = 0x00A1
WM_SETCURSOR = 0x0020
WM_SYSCOMMAND = 0x0112
SC_SIZE = 0xF000
GWL_STYLE = -16
WS_CAPTION = 0x00C00000
SWP_FRAME_REFRESH = 0x0027
SM_CXFRAME = 32
SM_CXPADDEDBORDER = 92
CORNER_PREFERENCE_ATTRIBUTE = 33
ROUND_CORNERS = 2
HTCLIENT = 1
HTCAPTION = 2
HTLEFT, HTRIGHT, HTTOP, HTTOPLEFT, HTTOPRIGHT, HTBOTTOM, HTBOTTOMLEFT, HTBOTTOMRIGHT = range(10, 18)
MESSAGE_OFFSET = ct.sizeof(wt.HWND)
# Windows' own resize cursors: across, up and down, and the two diagonals.
IDC_SIZEWE, IDC_SIZENS, IDC_SIZENWSE, IDC_SIZENESW = 32644, 32645, 32642, 32643
EDGE_CURSORS = {
	HTLEFT: IDC_SIZEWE, HTRIGHT: IDC_SIZEWE, HTTOP: IDC_SIZENS, HTBOTTOM: IDC_SIZENS,
	HTTOPLEFT: IDC_SIZENWSE, HTBOTTOMRIGHT: IDC_SIZENWSE, HTTOPRIGHT: IDC_SIZENESW, HTBOTTOMLEFT: IDC_SIZENESW,
}
EDGE_RESULTS = {
	(True, False, True, False): HTTOPLEFT, (True, False, False, True): HTTOPRIGHT,
	(False, True, True, False): HTBOTTOMLEFT, (False, True, False, True): HTBOTTOMRIGHT,
	(True, False, False, False): HTTOP, (False, True, False, False): HTBOTTOM,
	(False, False, True, False): HTLEFT, (False, False, False, True): HTRIGHT,
}

GRIP_EDGES = {
	'left': Qt.LeftEdge, 'right': Qt.RightEdge, 'top': Qt.TopEdge, 'bottom': Qt.BottomEdge,
	'top_left': Qt.TopEdge | Qt.LeftEdge, 'top_right': Qt.TopEdge | Qt.RightEdge,
	'bottom_left': Qt.BottomEdge | Qt.LeftEdge, 'bottom_right': Qt.BottomEdge | Qt.RightEdge,
}
GRIP_CURSORS = {
	'left': Qt.SizeHorCursor, 'right': Qt.SizeHorCursor, 'top': Qt.SizeVerCursor, 'bottom': Qt.SizeVerCursor,
	'top_left': Qt.SizeFDiagCursor, 'bottom_right': Qt.SizeFDiagCursor,
	'top_right': Qt.SizeBDiagCursor, 'bottom_left': Qt.SizeBDiagCursor,
}


@lru_cache(maxsize=32)
def title_icon(name, color):
	pixmap = QPixmap(ICON_CANVAS, ICON_CANVAS)
	pixmap.setDevicePixelRatio(ICON_PIXEL_RATIO)
	pixmap.fill(Qt.transparent)
	painter = QPainter(pixmap)
	painter.setRenderHint(QPainter.Antialiasing)
	painter.setBrush(Qt.NoBrush)
	painter.setPen(QPen(QColor(color), ICON_STROKE, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
	size = ICON_CANVAS / ICON_PIXEL_RATIO
	inset = ICON_STROKE / 2 + 1
	if name == 'minimize':
		painter.drawLine(QPointF(inset, size / 2), QPointF(size - inset, size / 2))
	elif name == 'maximize':
		painter.drawRoundedRect(QRectF(inset, inset, size - 2 * inset, size - 2 * inset), 2, 2)
	elif name == 'restore':
		back = size * .3
		painter.drawPolyline([QPointF(inset + back, inset + back * .4), QPointF(inset + back, inset),
							QPointF(size - inset, inset), QPointF(size - inset, size - inset - back),
							QPointF(size - inset - back * .4, size - inset - back)])
		painter.drawRoundedRect(QRectF(inset, inset + back, size - 2 * inset - back, size - 2 * inset - back), 2, 2)
	else:
		painter.drawLine(QPointF(inset, inset), QPointF(size - inset, size - inset))
		painter.drawLine(QPointF(size - inset, inset), QPointF(inset, size - inset))
	painter.end()
	return QIcon(pixmap)


class TitleButton(QAbstractButton):
	def __init__(self, highlighted=False):
		super().__init__()
		self.highlighted = highlighted
		self.setFocusPolicy(Qt.NoFocus)
		self.setFixedSize(TITLE_BUTTON_SIZE)
		self.setIconSize(QSize(TITLE_ICON_SIZE, TITLE_ICON_SIZE))
		self.pressed.connect(play_button_sound)

	def face_rect(self):
		"""The raised face and its depth offset. The button spans the title band's height, and the whole button,
		face and depth, is centered on the band's face."""
		panel_face_middle = (self.height() - surface_depth()) / 2
		face = QRectF(QPointF(), QSizeF(TITLE_BUTTON_FACE))
		face.moveCenter(QPointF(self.width() / 2, panel_face_middle))
		offset = control_offset(self, face, min(ui_depth(), TITLE_BUTTON_MAX_DEPTH))
		return face.translated(-offset.x(), -offset.y() / 2), offset

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		face_role = 'themeHighlight' if self.highlighted else 'themeAccent'
		color = QColor(QApplication.instance().property(face_role) or '#ff9800')
		face, offset = self.face_rect()
		radius = corner_radius(TITLE_BUTTON_ROUNDING, face.width(), face.height())
		painter.setPen(Qt.NoPen)
		# Like the other controls, the button casts a shadow as deep as it stands.
		raised = not self.isDown()
		if not raised:
			face.translate(offset)
		body_offset = offset if raised else QPointF()
		shadow = control_shadow(offset.y())
		if not shadow.isNull():
			footprint = control_shadow_body(face.width(), face.height(), radius, body_offset.x(), body_offset.y(),
											shadow.x(), shadow.y())
			painter.fillPath(footprint.translated(face.topLeft()), shadow_color())
		if raised:
			body = control_body(face.width(), face.height(), radius, offset.x(), offset.y())
			painter.fillPath(body.translated(face.topLeft()), color.darker(125))
		painter.setBrush(color)
		painter.drawRoundedRect(face, radius, radius)
		icon = QRectF(0, 0, TITLE_ICON_SIZE, TITLE_ICON_SIZE)
		icon.moveCenter(face.center())
		self.icon().paint(painter, icon.toRect())
		painter.end()


class TitleBar(QWidget):
	wrapChanged = Signal()

	def __init__(self, window, with_size_buttons):
		super().__init__(window)
		self.setObjectName('windowTitleBar')
		# Controls placed in the bar are no thicker than its own buttons.
		self.setProperty('maxThickness', TITLE_BUTTON_MAX_DEPTH)
		layout = QHBoxLayout(self)
		layout.setContentsMargins(TITLE_TEXT_INDENT, 0, FRAME_BAND, 0)
		layout.setSpacing(TITLE_BUTTON_SPACING)
		self.title = QLabel(window.windowTitle())
		self.title.setObjectName('windowTitle')
		self.title.setAttribute(Qt.WA_TransparentForMouseEvents)
		self.title.setStyleSheet('background: transparent;')
		layout.addWidget(self.title)
		layout.addStretch(1)
		self.content = None
		self.content_top = 0
		self.wrapped = False
		self.buttons = {}
		names = ('minimize', 'maximize', 'close') if with_size_buttons else ('close',)
		for name in names:
			button = TitleButton(highlighted=name == 'close')
			button.setAccessibleName(name.title())
			# The window's own buttons keep to the top, however thick the bar grows.
			layout.addWidget(button, 0, Qt.AlignTop)
			self.buttons[name] = button
		self.buttons['close'].clicked.connect(window.close)
		if with_size_buttons:
			self.buttons['minimize'].clicked.connect(window.showMinimized)
			self.buttons['maximize'].clicked.connect(self.toggle_maximized)
		self.refresh()

	def toggle_maximized(self):
		window = self.window()
		window.showNormal() if window.isMaximized() else window.showMaximized()

	def refresh(self):
		self.title.setText(self.window().windowTitle())
		app = QApplication.instance()
		for name, button in self.buttons.items():
			shown = 'restore' if name == 'maximize' and self.window().isMaximized() else name
			color = app.property('themeAccent' if button.highlighted else 'themeBackgroundAccent') or '#cfe10e'
			button.setIcon(title_icon(shown, QColor(color).name()))
			button.setAccessibleName(shown.title())

	def set_content(self, widget):
		"""Put the widget in the bar, filling the room between the title and the window's buttons."""
		widget.setParent(self)
		widget.show()
		widget.stackUnder(next(iter(self.buttons.values())))
		self.content = widget
		self.place_content()

	def align_content(self, face_top):
		"""Raise the content so the face of a control in it, this far down the content, starts where the window
		buttons' faces do. Any empty room above it runs past the bar's top."""
		button = next(iter(self.buttons.values()))
		self.content_top = round(button.face_rect()[0].top()) - face_top
		self.place_content()

	def wrapped_top(self):
		return self.content_top + (TITLE_BAR_HEIGHT - TITLE_PANEL_PADDING if self.wrapped else 0)

	def content_bottom(self):
		if self.content is None or self.content.isHidden():
			return 0
		return self.wrapped_top() + self.content.minimumHeight()

	def place_content(self):
		content = self.content
		if content is None:
			return
		layout = self.layout()
		left = self.title.geometry().right() + layout.spacing() if self.title.isVisible() else layout.contentsMargins().left()
		buttons_width = sum(button.width() for button in self.buttons.values()) + layout.spacing() * len(self.buttons)
		# The content's side room may run under the window buttons' own, so the faces keep the buttons' gap.
		edge = self.width() - layout.contentsMargins().right() + CONTROL_HEADROOM - TITLE_BUTTON_ROOM
		right = edge - buttons_width - TITLE_CONTENT_GAP
		needed = content.smallest_width() if hasattr(content, 'smallest_width') else content.sizeHint().width()
		wrapped = needed > right - left
		if wrapped:
			# The row's text starts as far in from the left as the faces on its right end from the right.
			left = self.width() - edge + CONTROL_HEADROOM
			right = edge
		if wrapped != self.wrapped:
			self.wrapped = wrapped
			self.wrapChanged.emit()
		content.setGeometry(left, self.wrapped_top(), max(0, right - left), content.minimumHeight())

	def resizeEvent(self, event):
		super().resizeEvent(event)
		self.place_content()

	def control_at(self, point):
		"""Whether a control is under the point, so a press there goes to it rather than moving the window."""
		widget = self.childAt(point)
		while widget is not None and widget is not self:
			if isinstance(widget, (QAbstractButton, QAbstractSlider, QComboBox)) or widget.focusPolicy() != Qt.NoFocus:
				return True
			widget = widget.parentWidget()
		return False

	def mousePressEvent(self, event):
		if event.button() == Qt.LeftButton and sys.platform != 'win32' and self.window().windowHandle() is not None:
			self.window().windowHandle().startSystemMove()
			event.accept()
			return
		super().mousePressEvent(event)

	def mouseDoubleClickEvent(self, event):
		if event.button() == Qt.LeftButton and 'maximize' in self.buttons:
			self.toggle_maximized()
			event.accept()
			return
		super().mouseDoubleClickEvent(event)


def rounded_polygon(points, radius):
	"""A closed path through the points with every corner, inward or outward, rounded to the radius."""
	path = QPainterPath()
	count = len(points)
	for index, corner in enumerate(points):
		before, after = points[index - 1], points[(index + 1) % count]
		incoming, outgoing = corner - before, after - corner
		incoming_length = (incoming.x() ** 2 + incoming.y() ** 2) ** .5
		outgoing_length = (outgoing.x() ** 2 + outgoing.y() ** 2) ** .5
		corner_radius = min(radius, incoming_length / 2, outgoing_length / 2)
		start = corner - incoming / incoming_length * corner_radius
		end = corner + outgoing / outgoing_length * corner_radius
		handle = corner_radius * (1 - CIRCLE_HANDLE)
		if index == 0:
			path.moveTo(start)
		else:
			path.lineTo(start)
		path.cubicTo(start + incoming / incoming_length * handle, end - outgoing / outgoing_length * handle, end)
	path.closeSubpath()
	return path


def frame_opening(left, right, bottom, title_left, title_bottom, beside_top, radius):
	if title_left <= left:
		corners = [(left, title_bottom), (right, title_bottom), (right, bottom), (left, bottom)]
	else:
		corners = [(title_left, title_bottom), (right, title_bottom), (right, bottom), (left, bottom),
				(left, beside_top), (title_left, beside_top)]
	return rounded_polygon([QPointF(x, y) for x, y in corners], radius)


@lru_cache(maxsize=8)
def frame_paths(width, height, title_height, title_left, beside_top, footer_top, depth, radius, left_column_right=None,
				right_column_left=None):
	"""The frame's face and its body around the content opening. Like the panels, the body ends where the frame
	does at zero thickness, and leans toward the window's middle more the farther out an edge sits, so the face
	gives up room as the thickness grows. Built from even-odd outlines, since Qt's path subtraction breaks at some sizes."""
	bottom = height - FRAME_BAND if footer_top is None else footer_top
	left = FRAME_BAND if left_column_right is None else max(FRAME_BAND, left_column_right)
	right = width - FRAME_BAND if right_column_left is None else min(width - FRAME_BAND, right_column_left)
	merged = title_left > left

	def unpushed(x):
		return (x - depth) / (1 - 2 * depth / width)

	face = QPainterPath()
	face.setFillRule(Qt.OddEvenFill)
	face.addRect(QRectF(0, 0, width, height))
	body = QPainterPath()
	body.setFillRule(Qt.OddEvenFill)
	body.addRect(QRectF(0, 0, width, height))
	if right - left <= 2 * radius:
		# The merged side covers the whole window, so the frame has no opening.
		return face, body
	face.addPath(frame_opening(unpushed(left), unpushed(right), bottom, unpushed(title_left) if merged else unpushed(left),
							title_height - depth, beside_top - depth, radius))
	body.addPath(frame_opening(left, right, bottom, title_left, title_height, beside_top, radius))
	return face, body


class FrameBackdrop(QWidget):
	def __init__(self, window):
		super().__init__(window)
		self.title_left = 0
		self.merged = None
		self.side = None
		self.right_column = None
		self.right_band = 0
		self.footer = None
		self.footer_gap = 0
		self.title_extension = None
		self.title_bar_height = TITLE_BAR_HEIGHT
		self.title_extension_gap = 0
		self.setAttribute(Qt.WA_TransparentForMouseEvents)

	def merged_columns(self):
		"""Where the merged left column ends and the right band starts, or None for either that isn't merged."""
		side, column = self.side, self.right_column
		side_right = (side.mapTo(self.parentWidget(), QPoint(side.width(), 0)).x()
					if side is not None and side.isVisible() else None)
		column_left = self.width() - self.right_band if column is not None and column.isVisible() else None
		return side_right, column_left

	def opening_sides(self):
		side_right, column_left = self.merged_columns()
		left = FRAME_BAND if side_right is None else max(FRAME_BAND, side_right)
		right = self.width() - FRAME_BAND if column_left is None else min(self.width() - FRAME_BAND, column_left)
		return left, right

	def title_height(self):
		extension = self.title_extension
		if extension is None or not extension.isVisible():
			return self.title_bar_height
		bottom = extension.mapTo(self.parentWidget(), QPoint(0, extension.height())).y()
		return max(self.title_bar_height, bottom + self.title_extension_gap)

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		color = QColor(QApplication.instance().property('themeBackground') or BUILDING_GRAY)
		if isinstance(self.window(), QDialog) and not has_dark_base(self.window()):
			color = color.darker(PANEL_SHADE)
		radius = corner_radius(FRAME_ROUNDING)
		merged = self.merged
		depth = surface_depth()
		beside_top = (merged.mapTo(self.parentWidget(), QPoint()).y() + merged.background_rect().height()
					if merged is not None and merged.isVisible() else FRAME_BAND)
		beside_top = max(beside_top, self.title_height())
		footer = self.footer
		footer_top = (footer.mapTo(self.parentWidget(), QPoint()).y() - self.footer_gap
					if footer is not None and footer.isVisible() else None)
		side_right, column_left = self.merged_columns()
		face, body = frame_paths(self.width(), self.height(), self.title_height(), self.title_left, beside_top, footer_top,
								depth, radius, side_right, column_left)
		painter.fillPath(body, color.darker(125))
		painter.fillPath(face, color)
		painter.end()


class ResizeGrip(QWidget):
	def __init__(self, window, edge):
		super().__init__(window)
		self.edge = edge
		self.setCursor(GRIP_CURSORS[edge])

	def mousePressEvent(self, event):
		if event.button() == Qt.LeftButton and self.window().windowHandle() is not None:
			self.window().windowHandle().startSystemResize(GRIP_EDGES[self.edge])
			event.accept()


class WindowFrame(QObject):
	titleHeightChanged = Signal()

	@property
	def window(self):
		# Looked up rather than kept, so the frame never keeps a closed window alive.
		return self.parent()

	def __init__(self, window, frames):
		super().__init__(window)
		self.frames = frames
		self.merged = None
		window.setWindowFlag(Qt.FramelessWindowHint, True)
		self.content_margins = window.contentsMargins()
		self.backdrop = FrameBackdrop(window)
		self.title_bar = TitleBar(window, not isinstance(window, QDialog))
		self.title_bar.wrapChanged.connect(self.fit_title_bar)
		self.set_content_top(self.title_bar_height() - TITLE_CONTENT_OVERLAP)
		self.grips = {} if sys.platform == 'win32' else {edge: ResizeGrip(window, edge) for edge in GRIP_EDGES}
		self.place()
		window.installEventFilter(self)

	def set_content_top(self, top):
		margins = self.content_margins
		bottom = 0 if self.backdrop.footer is not None else FRAME_BAND
		self.window.setContentsMargins(margins.left() + FRAME_BAND, margins.top() + top,
									margins.right() + FRAME_BAND, margins.bottom() + bottom)
		self.content_top = top

	def set_footer(self, widget, gap):
		"""Grow the frame up around the widget at the bottom of the window, to the gap above it.
		The window's own layout then places the widget, with no frame margin below it."""
		self.backdrop.footer = widget
		self.backdrop.footer_gap = gap
		widget.installEventFilter(self)
		self.set_content_top(self.content_top)
		self.place()

	def extend_title(self, widget, gap):
		"""Grow the frame's top band down around the widget, to the gap below it, so the widget sits on the frame."""
		self.backdrop.title_extension = widget
		self.backdrop.title_extension_gap = gap
		widget.setProperty('onWindowFrame', True)
		widget.installEventFilter(self)
		self.place()

	def merge_side(self, widget):
		"""Grow the frame's left band over the widget, which then sits on the frame instead of its own panel."""
		if widget is self.backdrop.side:
			return
		for column, on_frame in ((self.backdrop.side, False), (widget, True)):
			if column is not None:
				column.setProperty('onWindowFrame', on_frame)
				column.update()
		self.backdrop.side = widget
		if widget is not None:
			for watched in (widget, widget.parentWidget()):
				watched.installEventFilter(self)
		self.place()

	def title_bar_height(self):
		return self.backdrop.title_bar_height

	def set_title_content(self, widget):
		"""Put the widget in the title bar, which grows thick enough to hold it."""
		self.title_bar.set_content(widget)
		widget.installEventFilter(self)
		self.fit_title_bar()

	def align_title_content(self, face_top):
		self.title_bar.align_content(face_top)
		self.fit_title_bar()

	def fit_title_bar(self):
		self.title_bar.place_content()
		content = self.title_bar.content
		height = max(TITLE_BAR_HEIGHT, self.title_bar.content_bottom()) if content is not None else TITLE_BAR_HEIGHT
		if height == self.backdrop.title_bar_height:
			return
		self.backdrop.title_bar_height = height
		if self.merged is None:
			self.set_content_top(height - TITLE_CONTENT_OVERLAP)
		self.place()
		self.titleHeightChanged.emit()

	def merge_right(self, widget, band_width):
		"""Widen the frame's right band to the given width while the widget shows, so the widget sits on the band."""
		if widget is not self.backdrop.right_column and widget is not None:
			for watched in (widget, widget.parentWidget()):
				watched.installEventFilter(self)
		self.backdrop.right_column = widget
		self.backdrop.right_band = band_width
		self.place()

	def merge_widget(self, widget):
		"""Grow the frame down around the widget, which then draws on the frame instead of its own panel.
		The title bar starts at its right edge, so the widget sits beside it."""
		if widget is self.merged:
			return
		if self.merged is not None:
			self.merged.setProperty('onWindowFrame', False)
			self.merged.updateGeometry()
			self.merged.update()
		self.merged = widget
		if widget is not None:
			widget.setProperty('onWindowFrame', True)
			widget.updateGeometry()
			widget.update()
			for watched in (widget, widget.parentWidget()):
				watched.installEventFilter(self)
		self.set_content_top(FRAME_BAND if widget is not None else self.title_bar_height() - TITLE_CONTENT_OVERLAP)
		self.title_bar.title.setVisible(widget is None)
		self.place()

	def resizable(self):
		return self.window.minimumSize() != self.window.maximumSize()

	def place(self):
		window = self.window
		merged = self.merged
		left = merged.mapTo(window, QPoint(merged.width(), 0)).x() if merged is not None else 0
		self.title_bar.setGeometry(left, 0, window.width() - left, self.title_bar_height())
		self.backdrop.title_left = left
		self.backdrop.merged = merged
		self.backdrop.setGeometry(window.rect())
		self.backdrop.lower()
		self.backdrop.update()
		self.title_bar.raise_()
		width, height = window.width(), window.height()
		grips = {
			'left': QRect(0, RESIZE_GRIP, RESIZE_GRIP, height - 2 * RESIZE_GRIP),
			'right': QRect(width - RESIZE_GRIP, RESIZE_GRIP, RESIZE_GRIP, height - 2 * RESIZE_GRIP),
			'top': QRect(RESIZE_GRIP, 0, width - 2 * RESIZE_GRIP, RESIZE_GRIP),
			'bottom': QRect(RESIZE_GRIP, height - RESIZE_GRIP, width - 2 * RESIZE_GRIP, RESIZE_GRIP),
			'top_left': QRect(0, 0, RESIZE_GRIP, RESIZE_GRIP),
			'top_right': QRect(width - RESIZE_GRIP, 0, RESIZE_GRIP, RESIZE_GRIP),
			'bottom_left': QRect(0, height - RESIZE_GRIP, RESIZE_GRIP, RESIZE_GRIP),
			'bottom_right': QRect(width - RESIZE_GRIP, height - RESIZE_GRIP, RESIZE_GRIP, RESIZE_GRIP),
		}
		shown = self.resizable() and not window.isMaximized()
		for edge, grip in self.grips.items():
			grip.setGeometry(grips[edge])
			grip.setVisible(shown)
		self.raise_grips()

	def raise_grips(self):
		"""Keep the resize grips above anything raised onto the frame's bands."""
		for grip in self.grips.values():
			grip.raise_()

	def eventFilter(self, watched, event):
		kind = event.type()
		if watched is not self.window:
			if watched is self.title_bar.content and kind in (QEvent.LayoutRequest, QEvent.Show, QEvent.Hide):
				self.fit_title_bar()
			if watched is self.merged and kind in (QEvent.MouseButtonPress, QEvent.MouseButtonDblClick):
				# The widget on the frame is part of the title bar, so it moves and maximizes the window too.
				return self.title_bar.event(event)
			if kind in (QEvent.Move, QEvent.Resize, QEvent.Show, QEvent.Hide):
				self.place()
			return False
		if kind in (QEvent.Resize, QEvent.ChildAdded):
			self.place()
		elif kind == QEvent.WindowTitleChange:
			self.title_bar.refresh()
		elif kind == QEvent.WindowStateChange:
			self.title_bar.refresh()
			self.place()
		elif kind == QEvent.Show:
			self.frames.prepare_native_window(self)
		return False


class WindowFrames(QAbstractNativeEventFilter):
	def __init__(self):
		super().__init__()
		self.app = QApplication.instance()
		self.supported = not running_on_android() and QApplication.platformName() in CUSTOM_FRAME_PLATFORMS
		self.system_frame = SYSTEM_FRAME_DEFAULT
		self.frames = WeakSet()
		self.handles = WeakValueDictionary()
		self.native = sys.platform == 'win32' and QApplication.platformName() == 'windows'
		if self.native:
			self.user32 = ct.windll.user32
			self.user32.GetWindowLongPtrW.restype = ct.c_ssize_t
			self.user32.GetWindowLongPtrW.argtypes = [wt.HWND, ct.c_int]
			self.user32.SetWindowLongPtrW.argtypes = [wt.HWND, ct.c_int, ct.c_ssize_t]
			self.user32.LoadCursorW.restype = ct.c_void_p
			self.user32.LoadCursorW.argtypes = [ct.c_void_p, ct.c_void_p]
			self.user32.SetCursor.argtypes = [ct.c_void_p]
			self.app.installNativeEventFilter(self)

	def attach(self, window):
		if not self.supported or self.system_frame:
			return None
		frame = WindowFrame(window, self)
		self.frames.add(frame)
		window.destroyed.connect(lambda *args, frame=frame: self.forget(frame))
		return frame

	def forget(self, frame):
		self.frames.discard(frame)
		for handle in [handle for handle, known in self.handles.items() if known is frame]:
			del self.handles[handle]

	def set_system_frame(self, system_frame):
		self.system_frame = bool(system_frame)

	def refresh(self):
		for frame in self.frames:
			frame.title_bar.refresh()
			frame.backdrop.update()

	def prepare_native_window(self, frame):
		if not self.native:
			return
		handle = int(frame.window.winId())
		for known in [known for known, other in self.handles.items() if other is frame]:
			del self.handles[known]
		self.handles[handle] = frame
		style = self.user32.GetWindowLongPtrW(handle, GWL_STYLE)
		if frame.resizable() and not style & WS_CAPTION:
			self.user32.SetWindowLongPtrW(handle, GWL_STYLE, style | WS_CAPTION)
			self.user32.SetWindowPos(handle, 0, 0, 0, 0, 0, SWP_FRAME_REFRESH)
		corners = ct.c_int(ROUND_CORNERS)
		ct.windll.dwmapi.DwmSetWindowAttribute(wt.HWND(handle), CORNER_PREFERENCE_ATTRIBUTE, ct.byref(corners), ct.sizeof(corners))

	def frame_thickness(self, handle):
		dpi = self.user32.GetDpiForWindow(wt.HWND(handle))
		return self.user32.GetSystemMetricsForDpi(SM_CXFRAME, dpi) + self.user32.GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi)

	def nativeEventFilter(self, event_type, message):
		address = int(message)
		kind = ct.c_uint.from_address(address + MESSAGE_OFFSET).value
		if kind not in (WM_NCCALCSIZE, WM_NCHITTEST, WM_NCLBUTTONDOWN, WM_SETCURSOR):
			return False, 0
		msg = wt.MSG.from_address(address)
		frame = self.handles.get(msg.hWnd or 0)
		if frame is None:
			return False, 0
		if kind == WM_NCCALCSIZE:
			if not msg.wParam:
				return False, 0
			if self.user32.IsZoomed(msg.hWnd):
				rect = wt.RECT.from_address(msg.lParam)
				thickness = self.frame_thickness(msg.hWnd)
				rect.left += thickness
				rect.top += thickness
				rect.right -= thickness
				rect.bottom -= thickness
			return True, 0
		if kind == WM_SETCURSOR:
			# Qt keeps its own cursor over the whole window, so the edges show the resize cursors from here.
			cursor = EDGE_CURSORS.get(msg.lParam & 0xffff)
			if cursor is None:
				return False, 0
			self.user32.SetCursor(self.user32.LoadCursorW(None, ct.c_void_p(cursor)))
			return True, 1
		if kind == WM_NCLBUTTONDOWN:
			# Qt never hands a press on the edges on to Windows, so the resize is started here instead.
			if not HTLEFT <= msg.wParam <= HTBOTTOMRIGHT:
				return False, 0
			self.user32.ReleaseCapture()
			self.user32.PostMessageW(wt.HWND(msg.hWnd), WM_SYSCOMMAND, SC_SIZE + msg.wParam - HTLEFT + 1, msg.lParam)
			return True, 0
		return True, self.hit_test(frame, msg.hWnd, ct.c_short(msg.lParam & 0xffff).value, ct.c_short(msg.lParam >> 16 & 0xffff).value)

	def hit_test(self, frame, handle, screen_x, screen_y):
		point = wt.POINT(screen_x, screen_y)
		self.user32.ScreenToClient(wt.HWND(handle), ct.byref(point))
		window = frame.window
		ratio = window.devicePixelRatioF()
		if frame.resizable() and not self.user32.IsZoomed(handle):
			border = self.frame_thickness(handle)
			width, height = round(window.width() * ratio), round(window.height() * ratio)
			edges = (point.y < border, point.y >= height - border, point.x < border, point.x >= width - border)
			if edges in EDGE_RESULTS:
				return EDGE_RESULTS[edges]
		local = QPoint(round(point.x / ratio), round(point.y / ratio))
		bar = frame.title_bar
		if bar.isVisible() and bar.geometry().contains(local) and not bar.control_at(bar.mapFrom(window, local)):
			return HTCAPTION
		merged = frame.merged
		# Controls resting on the merged widget stay clickable; only the widget itself moves the window.
		if merged is not None and merged.isVisible() and window.childAt(local) is merged:
			return HTCAPTION
		return HTCLIENT


shared_frames = None


def show_frame_through(widget, name):
	"""Stop a container from painting the window background over the frame."""
	widget.setObjectName(name)
	widget.setStyleSheet(f'QWidget#{name} {{ background: transparent; }}')


def window_frames():
	global shared_frames
	if shared_frames is None or shared_frames.app is not QApplication.instance():
		shared_frames = WindowFrames()
	return shared_frames


def use_app_frame(window):
	return window_frames().attach(window)
