"""A local desktop music player for Windows and Linux."""

import sys
import hashlib
import logging
import json
import os
import subprocess
import time
from functools import lru_cache
from collections import OrderedDict, deque
from math import ceil, floor
from pathlib import Path

from app_paths import ASSETS_DIR
from font_support import configure_font_rendering, font_families, load_handwriting_fonts, load_round_fallbacks

from PySide6.QtCore import QDir, QMargins, QEvent, QEasingCurve, QElapsedTimer, QFile, QIODevice, QLoggingCategory, QPoint, QPointF, QVariantAnimation, QRectF, QSignalBlocker, QSize, Qt, QThread, QTimer, QUrl, Signal, Slot

# Route FFmpeg output through Qt's severity-aware logger instead of native dumps.
os.environ['QT_FFMPEG_DEBUG'] = '1'
if sys.platform == 'win32':
	os.environ.setdefault('QT_FFMPEG_EXCLUDE_ENCODERS', 'h264_mf,hevc_mf,av1_mf')
QLoggingCategory.setFilterRules('*.debug=false\n*.info=false')
logging.basicConfig(level=logging.WARNING)
from PySide6.QtGui import QAction, QColor, QDesktopServices, QFont, QFontDatabase, QIcon, QImage, QKeySequence, QPainter, QPainterPath, QPen, QPixmap, QRegion, QTextLayout, QTextOption, QTransform
from PySide6.QtMultimedia import QAudioOutput, QMediaDevices, QMediaPlayer
from PySide6.QtWidgets import (
	QAbstractItemView, QApplication, QDialog, QFileSystemModel, QGraphicsOpacityEffect, QHBoxLayout,
	QHeaderView, QLabel, QLineEdit, QListView, QListWidget, QListWidgetItem, QLayout,
	QMainWindow, QScrollBar, QScroller, QSlider, QSizePolicy, QSplitter, QStackedLayout, QStackedWidget, QStyle, QStyledItemDelegate, QStyleOptionSlider, QStyleOptionViewItem, QTableWidget,
	QTableWidgetItem, QToolButton, QTreeView, QVBoxLayout, QWidget,
)
from shiboken6 import isValid

from library import folder_art, natural_key, read_track, scan_library
from file_paths import filesystem_path
from status_bar import FadingStatusBar
from metadata_editor import MetadataEditor
from album_grid import AlbumGrid
from open_case import CASE_FLIGHT_MS, AlbumPresentation, CaseFlight, CaseLayer, PLAYING_ROLE, PORTRAIT_SIDE_ROOM, case_duration
from overflow_controls import OverflowControls
from adaptive_workspace import PANE_GAP, AdaptiveWorkspace, ResponsiveTransport
from music_folders import choose_music_directory, music_directory
from themes import signed_setting_int, resolve_font, THEME_DEFAULT, ALBUM_SORT_DEFAULT, VOLUME_DEFAULT, BUILDING_GRAY, GRASS_GREEN, TIMELINE_COLOR, CLEANING_DEFAULT, COLOR_SETTINGS, NUMERIC_DEFAULTS, ChunkyBrand, ThemedButton as QPushButton, ThemedComboBox, ThemeSlider, accent_knob, chunky_style, corner_radius, draw_centered_text, round_stylesheet, text_style
from theme_settings import ThemeSettingsDialog, custom_color_settings, saved_color_themes
from theme_transition import ThemeTransition, strip_theme_colors
from live_scrollbars import install_live_scrollbars
from wheel_steps import WheelSteps
from folder_probe import FolderProbe
from raised_tooltip import install_raised_tooltips
from scroll_shadows import paint_scroll_background
from case_loader import CaseLoader, prepare_case
from case_loader import fitted as fitted_size
from case_shell import case_depth, case_frame_color, case_shadow_depth, paint_case_base, paint_cd_case, paint_shell, fitted_case_rect
from themes import WELL_SHADE, WELL_WALL_SHADE, control_offset, button_paint_rect, control_face, control_shadow, paint_raised_surface, paint_underline, raised_surface_face, surface_depth, ui_depth
from case_geometry import CASE_WIDTH, CASE_HEIGHT, CASE_PIXMAP_SIZE, sleeve_rect
from color_rules import timeline_colors
from settings_store import create_app_settings, library_cache_path
from themes import DEFAULT_THEME_IDS, THEME_FADE_MAX_SECONDS, ARTWORK_THEME_DEFAULT, ARTWORK_THEME_MODE_DEFAULT, UI_FONT_DEFAULT, CONTROL_HEADROOM, BUTTON_SHADOW, ThemedMenu, ThemeSaveIcon, button_scale, migrate_button_size
from app_theme import artwork_theme_colors, simplify_theme_colors
from button_sounds import prepare_button_sounds, play_button_sound
from case_sounds import prepare_case_sounds, play_case_sound
from audio_devices import selected_output
from themes import MERGED_NUMERIC_SETTINGS, MERGED_COLOR_SETTINGS, MARKER_COLOR_DEFAULT, FONT_SCALE_KEYS, font_sizes, migrate_font_settings
from app_identity import APP_NAME
from responsive import running_on_android
from touch_input import MINIMUM_TOUCH_TARGET, add_touch
from audio_levels import volume_gain
from android_media import AndroidMedia
from linux_media import LinuxMedia
from first_run import FirstRunDialog, apply_system_theme, needs_first_run
from session_palette import load_session_palette, save_session_palette
from windows_taskbar import WindowsTaskbar
from windows_title_bar import WindowsTitleBars
from window_frame import FRAME_BAND, SYSTEM_FRAME_DEFAULT, SYSTEM_FRAME_KEY, TITLE_BAR_HEIGHT, TITLE_BUTTON_FACE_GAP, TITLE_CONTENT_OVERLAP, TITLE_PANEL_PADDING, show_frame_through, use_app_frame, window_frames
from optical_discs import DiscEjector, DiscMonitor, DiscReader, audio_album, cached_audio_valid
from folder_search import search_icon_size, WIGGLE_WIDTH, FolderSearch, FolderSearchBar, wiggle_path
from listening_stats import RECAP_SHOWN_KEY, PlayTracker, pending_recap
from year_recap import RecapDialog


BASE_STYLE = """
QWidget { background: #16191e; color: #e9edf3; font-size: 13px; }
QMainWindow { background: #1c2128; }
QLabel#brand { font-size: 24px; font-weight: 700; color: #bddc9c; }
QLabel#heading { font-size: 26px; font-weight: 700; }
QLabel#muted { color: #94a0ae; }
QLabel#cover { background: transparent; }
QPushButton { background: #2b333e; border: 1px solid #3b4654; border-radius: 6px; padding: 9px 14px; }
QPushButton:hover { background: #3b4959; }
QPushButton:disabled { color: #68727e; }
QPushButton#previous, QPushButton#next { padding: 0px; min-height: 0px; }
QPushButton#play { background: #bddc9c; color: #16191e; border: none; }
QLineEdit { background: #222831; padding: 11px; border: none; border-radius: 6px; }
QPlainTextEdit { border: none; }
QTreeView { background: #1c2128; border: none; padding: 5px; }
QTreeView::item { height: 27px; }
QTreeView::item:selected { background: #3b4c3a; }
QListWidget { background: #16191e; border: none; outline: none; }
QListWidget::item { padding: 8px; border-radius: 8px; }
QListWidget::item:hover { background: #222b30; }
QListWidget::item:selected { background: #344735; color: #ffffff; }
QTableWidget { background: #1c2128; alternate-background-color: #191d23; border: none; }
QTableWidget::item { padding: 7px; }
QTableWidget::item:selected { background: #344735; }
QHeaderView::section { background: #262e38; padding: 9px; border: none; }
QSlider::groove:horizontal { height: 5px; background: #38424d; border-radius: 2px; }
QSlider::sub-page:horizontal { background: #bddc9c; border-radius: 2px; }
QSlider::handle:horizontal { background: #e0edcf; width: 12px; margin: -5px 0; border-radius: 6px; }
QSlider#timeline { min-height: 40px; }
QSlider#timeline::groove:horizontal { height: 32px; border-radius: 16px; }
QSlider#timeline::sub-page:horizontal { border-radius: 16px; }
QSlider#timeline::handle:horizontal { width: 36px; margin: -2px 0; border-radius: 18px; }
QSplitter::handle { background: transparent; border: none; image: none; }
QStatusBar { color: #94a0ae; }
QToolTip { background: #303945; color: #ffffff; border: 1px solid #566272; }
"""

TRANSPORT_PLAY_HEIGHT = 44
TRANSPORT_SKIP_HEIGHT = 32

STYLE = chunky_style(BASE_STYLE)
THEMES = {'chunky': ('Chunky landscape', STYLE)}


def load_app_font():
	app = QApplication.instance()
	if app.property('playerFontLoaded'):
		return
	path = ASSETS_DIR / 'fonts' / UI_FONT_DEFAULT
	font_id = QFontDatabase.addApplicationFont(str(path))
	families = QFontDatabase.applicationFontFamilies(font_id)
	if families:
		load_round_fallbacks()
		default_font = QFontDatabase.font(families[0], 'Bold', 10)
		default_font.setFamilies(font_families(families[0]))
		configure_font_rendering(default_font)
		app.setFont(default_font)
		marker_fonts = load_handwriting_fonts()
		app.setProperty('handwritingFonts', marker_fonts)
		app.setProperty('handwritingFamily', marker_fonts[0]['family'] if marker_fonts else families[0])
		app.setProperty('trackListFamily', families[0])
		catalog = []
		for font_path in sorted(path.parent.rglob('*')):
			if font_path.relative_to(path.parent).parts[0] in {'cjk', 'handwriting'}:
				continue
			if font_path.suffix.lower() not in {'.otf', '.ttf', '.ttc'}:
				continue
			loaded = QFontDatabase.addApplicationFont(str(font_path))
			bundled_families = QFontDatabase.applicationFontFamilies(loaded)
			for family in bundled_families:
				identity = font_path.relative_to(path.parent).as_posix()
				if len(bundled_families) > 1:
					identity += '::' + family
				catalog.append({'id': identity, 'name': font_path.name, 'family': family})
		catalog.extend({'id': 'handwriting/' + font['id'], 'name': font['name'], 'family': font['family']}
					for font in marker_fonts)
		app.setProperty('availableFonts', catalog)
		app.setProperty('playerFontLoaded', True)
	else:
		logging.warning('Unable to load app font: %s', path)


def time_text(seconds):
	seconds = max(0, int(seconds))
	hours, remainder = divmod(seconds, 3600)
	minutes, seconds = divmod(remainder, 60)
	return f'{hours}:{minutes:02}:{seconds:02}' if hours else f'{minutes}:{seconds:02}'


def handwritten_title_path(title, font, area, maximum=None):
	"""Fit actual glyph outlines, including overshoots and tilt, inside the sleeve."""
	font = QFont(font)
	rotation = QTransform().rotate(-4)
	if maximum is None:
		maximum = int(QApplication.instance().property('handwritingFontSize') or NUMERIC_DEFAULTS['handwriting_font_size'])
	for size in range(maximum, 5, -1):
		font.setPixelSize(size)
		layout = QTextLayout(title, font)
		option = QTextOption()
		option.setWrapMode(QTextOption.WordWrap)
		layout.setTextOption(option)
		path = QPainterPath()
		path.setFillRule(Qt.WindingFill)
		y = 0.0
		layout.beginLayout()
		while True:
			line = layout.createLine()
			if not line.isValid():
				break
			line.setLineWidth(area.width())
			ink = QPainterPath()
			ink.setFillRule(Qt.WindingFill)
			for run in line.glyphRuns():
				raw = run.rawFont()
				for glyph, position in zip(run.glyphIndexes(), run.positions()):
					ink.addPath(raw.pathForGlyph(glyph).translated(position))
			bounds = ink.boundingRect()
			if not ink.isEmpty():
				ink.translate((area.width() - bounds.width()) / 2 - bounds.left(), y - bounds.top())
				path.addPath(ink)
				y += bounds.height() + max(2, size * 0.14)
		layout.endLayout()
		path = rotation.map(path)
		bounds = path.boundingRect()
		if bounds.width() <= area.width() and bounds.height() <= area.height():
			break
	# Also handle unusually long titles that still exceed the space at 6px.
	bounds = path.boundingRect()
	if bounds.width() > area.width() or bounds.height() > area.height():
		scale = min(area.width() / bounds.width(), area.height() / bounds.height())
		path = QTransform().scale(scale, scale).map(path)
		bounds = path.boundingRect()
	path.translate(area.center() - bounds.center())
	return path


def case_ink_style(handwriting_font=None):
	"""Read the app-wide handwriting look on the GUI thread, for rendering elsewhere."""
	app = QApplication.instance()
	font = QFont(handwriting_font) if handwriting_font is not None else QFont(app.property('handwritingFamily') or 'cursive')
	return (font.toString(), app.property('handwritingColor') or '#1b2834',
			int(app.property('handwritingFontSize') or NUMERIC_DEFAULTS['handwriting_font_size']))


SLEEVE_PAPER = '#f2efdf'  # the plain cream sleeve of an album without art


def sleeve_bleed(sleeve, ratio):
	"""The sleeve grown out to whole pixels and one more, for the artwork to be drawn into.

	The sleeve's edges fall between pixels, so its edge pixels would be part art and part whatever lies
	under it. Reaching a little under the case's gray rim (painted over it later) keeps the edge solid.
	The stretch is a pixel or two in hundreds."""
	left = (floor(sleeve.left() * ratio) - 1) / ratio
	top = (floor(sleeve.top() * ratio) - 1) / ratio
	right = (ceil(sleeve.right() * ratio) + 1) / ratio
	bottom = (ceil(sleeve.bottom() * ratio) + 1) / ratio
	return QRectF(left, top, right - left, bottom - top)


def cd_case_image(artwork, title, ink_style, case_key=None, tray_color=None, cover=None):
	"""Render a jewel case around the sleeve; cover, when given, is the artwork already cropped square."""
	image = QImage(CASE_PIXMAP_SIZE, QImage.Format_ARGB32_Premultiplied)
	image.setDevicePixelRatio(CASE_PIXMAP_SIZE.width() / CASE_WIDTH)
	image.fill(Qt.transparent)
	painter = QPainter(image)
	painter.setRenderHint(QPainter.Antialiasing)
	painter.setRenderHint(QPainter.SmoothPixmapTransform)
	painter.setPen(Qt.NoPen)
	paint_shell(painter, case_key, artwork, tray_color)
	sleeve = sleeve_rect(QRectF(0, 0, CASE_WIDTH, CASE_HEIGHT))
	if cover is None:
		cover = QImage()
		if artwork:
			cover.loadFromData(artwork)
	if not cover.isNull():
		side = min(cover.width(), cover.height())
		source = QRectF((cover.width() - side) / 2, (cover.height() - side) / 2, side, side)
		painter.drawImage(sleeve_bleed(sleeve, image.devicePixelRatio()), cover, source)
	else:
		font_description, ink_color, maximum = ink_style
		font = QFont()
		font.fromString(font_description)
		painter.fillRect(sleeve_bleed(sleeve, image.devicePixelRatio()), QColor(SLEEVE_PAPER))
		painter.save()
		painter.setClipRect(sleeve)
		ink = handwritten_title_path(title, font, sleeve.adjusted(7, 7, -7, -7), maximum)
		painter.setPen(Qt.NoPen)
		painter.setBrush(QColor(ink_color))
		painter.drawPath(ink)
		painter.restore()
	painter.end()
	return image


def cd_case_pixmap(artwork, title, handwriting_font=None, case_key=None, tray_color=None):
	"""Render a jewel case around the sleeve, with crisp edges on HiDPI screens."""
	image = cd_case_image(artwork, title, case_ink_style(handwriting_font), case_key, tray_color)
	pixmap = QPixmap.fromImage(image)
	pixmap.setDevicePixelRatio(image.devicePixelRatio())
	return pixmap


@lru_cache(maxsize=256)
def transport_icon(name, color, disabled_color=None):
	if name == 'save-theme':
		return QIcon(ThemeSaveIcon())
	pixmap = QPixmap(64, 64)
	pixmap.setDevicePixelRatio(2)
	pixmap.fill(Qt.transparent)
	painter = QPainter(pixmap)
	painter.setRenderHint(QPainter.Antialiasing)
	painter.setBrush(QColor(color))
	painter.setPen(QPen(QColor(color), 4, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
	if name == 'settings':
		gear = QPainterPath()
		gear.addEllipse(QRectF(6, 6, 20, 20))
		tooth = QPainterPath()
		tooth.addRoundedRect(QRectF(-2.5, -14, 5, 7), 1.5, 1.5)
		for angle in range(0, 360, 45):
			gear = gear.united(QTransform().translate(16, 16).rotate(angle).map(tooth))
		hole = QPainterPath()
		hole.addEllipse(QRectF(11.5, 11.5, 9, 9))
		painter.setPen(Qt.NoPen)
		painter.drawPath(gear.subtracted(hole))
	elif name == 'album':
		painter.setBrush(Qt.NoBrush)
		painter.setPen(QPen(QColor(color), 3.5, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
		painter.drawRoundedRect(QRectF(5, 7, 22, 18), 3, 3)
		painter.drawLine(QPointF(11, 7), QPointF(11, 25))
	elif name == 'search':
		painter.setBrush(Qt.NoBrush)
		painter.setPen(QPen(QColor(color), 5, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
		painter.drawEllipse(QRectF(5.5, 5.5, 15, 15))
		painter.drawLine(QPointF(19.5, 19.5), QPointF(26, 26))
	elif name == 'collapse':
		painter.setBrush(Qt.NoBrush)
		painter.setPen(QPen(QColor(color), 5, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
		painter.drawPolyline([QPointF(20, 7), QPointF(11, 16), QPointF(20, 25)])
	elif name == 'clear':
		painter.setPen(QPen(QColor(color), 3.5, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
		painter.drawLine(QPointF(8, 8), QPointF(24, 24))
		painter.drawLine(QPointF(24, 8), QPointF(8, 24))
	elif name == 'pause':
		painter.setPen(Qt.NoPen)
		for x in (7, 20):
			painter.drawRoundedRect(QRectF(x, 5, 6, 22), 3, 3)
	else:
		points = [(11, 6), (25, 16), (11, 26)]
		if name == 'previous':
			points = [(23, 7), (11, 16), (23, 25)]
			painter.drawLine(7, 6, 7, 26)
		elif name == 'next':
			points = [(9, 7), (21, 16), (9, 25)]
			painter.drawLine(25, 6, 25, 26)
		elif name == 'eject':
			points = [(8, 18), (16, 6), (24, 18)]
			painter.drawRoundedRect(QRectF(7, 25, 18, 2), 1, 1)
		elif name == 'back':
			points = [(21, 6), (7, 16), (21, 26)]
		path = QPainterPath()
		path.moveTo(*points[0])
		for point in points[1:]:
			path.lineTo(*point)
		path.closeSubpath()
		painter.drawPath(path)
	painter.end()
	icon = QIcon(pixmap)
	if disabled_color is not None:
		icon.addPixmap(transport_icon(name, disabled_color).pixmap(QSize(32, 32)), QIcon.Disabled)
	return icon


def release_velocity(velocity, clock):
	"""A drag that stopped and was held before letting go is a placement, not a flick."""
	return 0.0 if clock.elapsed() > FLICK_HOLD_MS else velocity


class NowPlayingCover(QWidget):
	"""Scale the case to available space without imposing the artwork's size."""

	clicked = Signal()
	dragged = Signal(float)
	dragFinished = Signal(float)

	def __init__(self):
		super().__init__()
		self._pixmap = QPixmap()
		self.sheen_key = ''
		self.cover_pressed = False
		self.flight_hidden = False
		self.opened_elsewhere = False
		self.drag_enabled = False
		self.dragging = False
		self.press_y = 0.0
		self.last_y = 0.0
		self.drag_velocity = 0.0
		self.drag_clock = QElapsedTimer()
		self.auto_height = True
		self.baked = running_on_android()
		self.baked_case = QPixmap()
		self.baked_tag = None
		self.frozen_theme = None
		self.baked_width = 0.0
		self.resizing = False
		self.setMinimumSize(64, 64)
		self.setContentsMargins(10, 0, 10, 0)

	def sizeHint(self):
		return QSize(210, 220)

	def resizeEvent(self, event):
		super().resizeEvent(event)
		if not self.auto_height:
			return
		height = self.heightForWidth(self.width())
		if self.minimumHeight() != height or self.maximumHeight() != height:
			self.setFixedHeight(height)

	def heightForWidth(self, width):
		return max(64, round(max(1, width - 20) * CASE_HEIGHT / CASE_WIDTH))

	def setPixmap(self, pixmap):
		self._pixmap = pixmap
		self.update()

	def pixmap(self):
		return self._pixmap

	def case_depth(self):
		return case_depth(self.image_rect().width())

	def shadow_depth(self):
		return case_shadow_depth(self.image_rect().width())

	def image_rect(self):
		# Sat on the floor: when the width, not the height, limits the case, the spare height goes above it,
		# so the case and the title under it never shift as a drag nears full size.
		return fitted_case_rect(self.contentsRect(), bottom=True)

	def case_center_x(self):
		rect = self.image_rect()
		return rect.center().x() - control_offset(self, rect, self.case_depth()).x()

	def case_span(self):
		rect = self.image_rect()
		shift = control_offset(self, rect, self.case_depth()).x()
		return rect.left() - shift, rect.right() - shift

	def widest_case_span(self):
		"""Where the case's edges sit when it fills the full width."""
		area = QRectF(self.contentsRect())
		area.setHeight(area.width() * 4)
		rect = fitted_case_rect(area)
		shift = control_offset(self, rect, case_depth(rect.width())).x()
		return rect.left() - shift, rect.right() - shift

	def on_case(self, position):
		return not self._pixmap.isNull() and self.image_rect().contains(position)

	def on_grip(self, position):
		"""Above the case's bottom edge, including the strip between it and the heading, a drag resizes."""
		return self.drag_enabled and not self._pixmap.isNull() and position.y() <= self.image_rect().bottom()

	def mousePressEvent(self, event):
		position = event.position()
		if event.button() == Qt.LeftButton and (self.on_case(position) or self.on_grip(position)):
			self.cover_pressed = True
			self.dragging = False
			self.press_y = self.last_y = event.globalPosition().y()
			self.drag_velocity = 0.0
			self.drag_clock.start()
			event.accept()
		else:
			super().mousePressEvent(event)

	def mouseMoveEvent(self, event):
		if not self.cover_pressed and not self._pixmap.isNull():
			position = event.position()
			self.setCursor(Qt.PointingHandCursor if self.on_case(position)
						else Qt.SizeVerCursor if self.on_grip(position) else Qt.ArrowCursor)
		if not (self.cover_pressed and self.drag_enabled):
			super().mouseMoveEvent(event)
			return
		y = event.globalPosition().y()
		if not self.dragging and abs(y - self.press_y) >= 6:
			self.dragging = True
			self.last_y = self.press_y
			self.setCursor(Qt.SizeVerCursor)
		if self.dragging:
			delta = y - self.last_y
			elapsed = max(1, self.drag_clock.restart())
			self.drag_velocity = delta * 1000 / elapsed
			self.last_y = y
			if delta:
				self.dragged.emit(delta)
		event.accept()

	def mouseReleaseEvent(self, event):
		if event.button() == Qt.LeftButton and self.cover_pressed:
			self.cover_pressed = False
			if self.dragging:
				self.dragging = False
				self.setCursor(Qt.PointingHandCursor)
				self.dragFinished.emit(release_velocity(self.drag_velocity, self.drag_clock))
			elif not self._pixmap.isNull() and self.image_rect().contains(event.position()):
				self.clicked.emit()
			event.accept()
		else:
			super().mouseReleaseEvent(event)

	def paintEvent(self, event):
		target = self.image_rect()
		if self._pixmap.isNull() or target.isEmpty():
			return
		painter = QPainter(self)
		if self.flight_hidden or self.opened_elsewhere:
			paint_case_base(painter, target)
			return
		painter.setRenderHint(QPainter.SmoothPixmapTransform)
		if self.baked:
			self.paint_baked(painter, target)
		else:
			self.paint_case(painter, target)

	def paint_case(self, painter, target):
		lighting = None
		source = getattr(self, 'lighting_source', None)
		if source is not None:
			origin = self.mapFromGlobal(source.mapToGlobal(QPoint()))
			lighting = QRectF(source.rect()).translated(origin)
		paint_cd_case(painter, self, target, self._pixmap, self.sheen_key, visible=lighting, shadow=True,
					depth=self.case_depth(), shadow_depth=self.shadow_depth())

	def paint_baked(self, painter, target):
		"""Copy a finished case, stretching the last one while a swipe resizes it."""
		ratio = self.devicePixelRatioF()
		margin = 2 * (case_depth(target.width()) + case_shadow_depth(target.width())) + 4
		theme = self.frozen_theme or QApplication.instance().property('themeBackground')
		tag = self.sheen_key, self._pixmap.cacheKey(), ratio, theme
		if tag != self.baked_tag or (not self.resizing and abs(target.width() - self.baked_width) > .5):
			self.baked_case = QPixmap(ceil((target.width() + 2 * margin) * ratio), ceil((target.height() + 2 * margin) * ratio))
			self.baked_case.setDevicePixelRatio(ratio)
			self.baked_case.fill(Qt.transparent)
			layer = QPainter(self.baked_case)
			layer.setRenderHint(QPainter.SmoothPixmapTransform)
			layer.translate(margin - target.x(), margin - target.y())
			self.paint_case(layer, target)
			layer.end()
			self.baked_tag, self.baked_width = tag, target.width()
		scale = target.width() / self.baked_width
		painter.drawPixmap(QRectF(target.x() - margin * scale, target.y() - margin * scale,
								self.baked_case.deviceIndependentSize().width() * scale,
								self.baked_case.deviceIndependentSize().height() * scale),
						self.baked_case, QRectF(self.baked_case.rect()))


class BrowserColumn(QSplitter):
	"""The file browser and now playing share one raised panel in the browser's shade."""

	def paintEvent(self, event):
		if self.property('onWindowFrame'):
			self.fit_face(QRectF(self.rect()))
			return
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		color = QColor(QApplication.instance().property('themeBackground') or BUILDING_GRAY)
		face = paint_raised_surface(painter, self, QRectF(self.rect()), color)
		painter.end()
		self.fit_face(face)

	def fit_face(self, face):
		# Everything on the panel sits on its face, so it moves with the face as Thickness changes.
		margins = QMargins(round(face.left()), round(face.top()), round(self.width() - face.right()),
						round(self.height() - face.bottom()))
		if margins != self.contentsMargins():
			self.setContentsMargins(margins)


class HeaderPanel(QWidget):
	"""A raised panel in the browser's shade behind the album header's controls, floating over the albums.
	The controls keep empty room above their base to rise into; the panel's top edge cuts into it, leaving
	the base centered on the face."""
	heightChanged = Signal()

	def __init__(self, header, parent):
		super().__init__(parent)
		self.header = header
		header.setParent(self)
		header.installEventFilter(self)

	def base_height(self):
		return self.header.minimumHeight() - HEADER_ROOM_ABOVE_BASE - BUTTON_SHADOW

	def sizeHint(self):
		return QSize(self.header.sizeHint().width(), self.base_height() + 2 * HEADER_PANEL_PADDING + ceil(surface_depth()))

	def minimumSizeHint(self):
		return QSize(0, self.sizeHint().height())

	def eventFilter(self, watched, event):
		if event.type() == QEvent.Resize:
			self.heightChanged.emit()
		return super().eventFilter(watched, event)

	def event(self, event):
		if event.type() == QEvent.LayoutRequest:
			self.heightChanged.emit()
			self.place_header()
		return super().event(event)

	def resizeEvent(self, event):
		super().resizeEvent(event)
		self.place_header()

	def place_header(self):
		face = raised_surface_face(self, QRectF(self.rect()), surface_depth())[0]
		left = round(face.left()) + HEADER_PANEL_SIDE_PADDING
		top = round(face.top()) + HEADER_PANEL_PADDING - HEADER_ROOM_ABOVE_BASE
		self.header.setGeometry(left, top, round(face.right()) - HEADER_PANEL_SIDE_PADDING - left, self.header.minimumHeight())

	def paintEvent(self, event):
		if self.height() != self.sizeHint().height():
			self.heightChanged.emit()
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		color = QColor(QApplication.instance().property('themeBackground') or BUILDING_GRAY)
		paint_raised_surface(painter, self, QRectF(self.rect()), color)
		painter.end()
		self.place_header()


class NowPlayingPanel(QWidget):
	geometryChanged = Signal()

	def __init__(self):
		super().__init__()
		self.content = QWidget(self)
		# The browser column's panel shows through, so the app-wide widget background must not cover it.
		self.content.setStyleSheet('background: transparent;')
		self.content.installEventFilter(self)
		self.content.setMouseTracking(True)  # for the resize cursor over the grip's margins
		self.cover = None
		self.resizable = False
		# Desktop sizes itself to its content, so a drag there limits the case's height instead of
		# moving a splitter. None lets the case take the full width again.
		self.cover_limit = None
		self.progress = 0.0
		self.content_height = 0
		self.expanded = False
		self.arranging = False
		self.animation = QVariantAnimation(self)
		self.animation.setDuration(900)
		self.animation.setEasingCurve(QEasingCurve.InOutSine)
		self.animation.valueChanged.connect(self.set_progress)
		self.animation.finished.connect(self.finish)
		self.setFixedHeight(0)
		self.hide()

	def reveal(self, expanded, animate=True):
		if self.expanded == expanded:
			self.arrange()
			return
		self.expanded = expanded
		self.animation.stop()
		if not animate or not self.window().isVisible():
			self.setVisible(expanded)
			self.arrange()
			self.set_progress(1.0 if expanded else 0.0)
			self.finish()
			return
		self.show()
		self.arrange()
		target = 1.0 if expanded else 0.0
		with QSignalBlocker(self.animation):
			self.animation.setStartValue(self.progress)
			self.animation.setEndValue(target)
			self.animation.setDuration(max(180, round((900 if expanded else 420) * abs(target - self.progress))))
			self.animation.setCurrentTime(0)
		self.animation.start()

	def set_progress(self, value):
		self.progress = float(value)
		if self.resizable:
			return
		height = round(self.content_height * self.progress)
		if self.maximumHeight() != height:
			self.setFixedHeight(height)
			self.geometryChanged.emit()

	def set_cover_limit(self, limit):
		limit = None if limit is None else max(0, round(limit))
		if limit != self.cover_limit:
			self.cover_limit = limit
			self.arrange()

	def set_resizable(self, resizable):
		if resizable == self.resizable:
			return
		self.resizable = resizable
		if resizable:
			self.setMinimumHeight(0)
			self.setSizePolicy(QSizePolicy.Preferred, QSizePolicy.Expanding)
		self.arrange()

	def balance_title_gap(self):
		"""Leave as much panel below the title's descenders as there is between the case's shadow and its capitals."""
		layout = self.content.layout()
		title = layout.itemAt(layout.count() - 1).widget()
		metrics = title.fontMetrics()
		height = title.sizeHint().height()
		baseline = (height - metrics.height()) / 2 + metrics.ascent()
		shadow_bottom = self.cover.image_rect().bottom() + control_shadow(self.cover.shadow_depth()).y()
		above = (self.cover.height() - shadow_bottom) + layout.spacing() + baseline - metrics.capHeight()
		below = height - (baseline + metrics.descent())
		margins = layout.contentsMargins()
		bottom = max(0, int(above - below))
		if margins.bottom() != bottom:
			margins.setBottom(bottom)
			layout.setContentsMargins(margins)

	def arrange(self):
		if self.arranging or self.cover is None or self.content.layout() is None:
			return
		self.arranging = True
		try:
			self.balance_title_gap()
			cover_height = self.cover.heightForWidth(self.width())
			other_height = self.content.layout().sizeHint().height() - self.cover.height()
			if self.resizable:
				maximum = cover_height + other_height
				if self.maximumHeight() != maximum:
					self.setMaximumHeight(maximum)
					self.geometryChanged.emit()
				cover_height = min(cover_height, max(0, self.height() - other_height))
			elif isinstance(self.parentWidget(), QSplitter):
				splitter = self.parentWidget()
				available = splitter.contentsRect().height() - splitter.widget(0).minimumHeight() - splitter.handleWidth()
				cover_height = min(cover_height, max(0, available - other_height))
				if self.cover_limit is not None:
					cover_height = min(cover_height, self.cover_limit)
			if self.cover.maximumHeight() != cover_height:
				self.cover.setFixedHeight(cover_height)
			height = self.height() if self.resizable else self.content.layout().sizeHint().height()
			self.content_height = height
			if self.content.size() != QSize(self.width(), height):
				self.content.setGeometry(0, 0, self.width(), height)
				self.content.layout().setGeometry(self.content.rect())
			self.set_progress(self.progress)
		finally:
			self.arranging = False

	def grip_bottom(self):
		"""Everything from the panel's top down to the case's bottom edge is the grip, margins included."""
		return self.cover.geometry().top() + self.cover.image_rect().bottom()

	def forward_to_heading(self, event):
		"""The layout's margins and spacing belong to no control; presses there, down to the case's bottom
		edge, drag like the heading."""
		heading = getattr(self, 'heading', None)
		if heading is None or not heading.isVisible() or self.cover is None:
			return False
		in_grip = heading.drag_enabled and event.position().y() <= self.grip_bottom()
		if event.type() == QEvent.MouseMove and not heading.pressed:
			self.content.setCursor(Qt.SizeVerCursor if in_grip else Qt.ArrowCursor)
			return False
		if event.type() == QEvent.MouseButtonPress and in_grip:
			heading.mousePressEvent(event)
		elif event.type() == QEvent.MouseMove and heading.pressed:
			heading.mouseMoveEvent(event)
		elif event.type() == QEvent.MouseButtonRelease and heading.pressed:
			heading.mouseReleaseEvent(event)
		else:
			return False
		return True

	def finish(self):
		if not self.expanded:
			self.hide()
			if self.cover is not None:
				self.cover.setPixmap(QPixmap())

	def resizeEvent(self, event):
		super().resizeEvent(event)
		if self.resizable or event.size().width() != event.oldSize().width():
			self.arrange()
		self.geometryChanged.emit()

	def moveEvent(self, event):
		super().moveEvent(event)
		self.geometryChanged.emit()

	def event(self, event):
		if event.type() == QEvent.LayoutRequest and hasattr(self, 'arranging'):
			self.arrange()
		return super().event(event)

	def eventFilter(self, watched, event):
		if watched is self.content and event.type() in (QEvent.MouseButtonPress, QEvent.MouseMove, QEvent.MouseButtonRelease):
			return self.forward_to_heading(event)
		if watched is self.content and event.type() == QEvent.LayoutRequest:
			self.arrange()
		elif watched is self.parentWidget() and event.type() == QEvent.Resize:
			self.arrange()
			self.geometryChanged.emit()
		return super().eventFilter(watched, event)


class ArtworkHeading(QLabel):
	"""Centered between the file browser's sunken edge and the top of the case.

	It is also a grip: dragging it (like dragging the case) resizes Now Playing, and the dots
	either side of the text say so."""

	dragged = Signal(float)
	dragFinished = Signal(float)

	def __init__(self, cover, browser=None, top_room=0):
		super().__init__('NOW PLAYING')
		self.cover = cover
		self.browser = browser
		self.top_room = top_room
		self.drag_enabled = True
		self.pressed = False
		self.dragging = False
		self.press_y = self.last_y = 0.0
		self.drag_velocity = 0.0
		self.drag_clock = QElapsedTimer()
		self.setCursor(Qt.SizeVerCursor)

	def sizeHint(self):
		hint = super().sizeHint()
		# A quarter flatter than the text plus the room above it, but never cutting into the letters.
		height = max(self.fontMetrics().height(), round((hint.height() + self.top_room) * HEADING_FLATTEN))
		return QSize(hint.width(), height)

	def minimumSizeHint(self):
		return self.sizeHint()

	def gap(self):
		rect = QRectF(self.rect())
		if self.browser is not None and self.browser.isVisible():
			edge = self.browser.mapToGlobal(QPoint(0, round(self.browser.well_rect().bottom())))
			rect.setTop(float(self.mapFromGlobal(edge).y()))
		case = self.cover.image_rect()
		top = case.top() - control_offset(self.cover, case, self.cover.case_depth()).y()
		rect.setBottom(float(self.mapFromGlobal(self.cover.mapToGlobal(QPoint(0, round(top)))).y()))
		return rect if rect.height() > 0 else QRectF(self.rect())

	def paintEvent(self, event):
		painter = QPainter(self)
		rect = self.gap().translated(self.cover.case_center_x() - self.width() / 2, 0)
		# The gap can reach above this strip (the browser's edge sits higher), so keep the letters
		# and grips inside it, or their tops get cut off.
		half = self.fontMetrics().capHeight() / 2 + 1
		middle = min(max(rect.center().y(), half), self.height() - half)
		rect.translate(0, middle - rect.center().y())
		draw_centered_text(painter, rect, self.font(), self.text(),
						QApplication.instance().property('textColor') or '#e9edf3')
		self.paint_grips(painter, rect)

	def paint_grips(self, painter, rect):
		"""Two rows of three dots each side of the text, in the colour of the raised panel's sides."""
		panel = QColor(QApplication.instance().property('themeBackground') or BUILDING_GRAY)
		ink = QPainterPath()
		ink.addText(0, 0, self.font(), self.text())
		capital = self.fontMetrics().capHeight()
		dot = max(3.0, capital * .32)
		pitch = dot * 1.7
		grip_width, grip_height = 2 * pitch + dot, pitch + dot
		gap = max(6.0, capital * .7)
		center = rect.center()
		half = ink.boundingRect().width() / 2
		painter.setRenderHint(QPainter.Antialiasing)
		painter.setPen(Qt.NoPen)
		painter.setBrush(panel.darker(125))  # paint_raised_surface's side shade
		for left in (center.x() - half - gap - grip_width, center.x() + half + gap):
			for row in range(2):
				for column in range(3):
					painter.drawEllipse(QRectF(left + column * pitch, center.y() - grip_height / 2 + row * pitch, dot, dot))

	def mousePressEvent(self, event):
		if event.button() == Qt.LeftButton and self.drag_enabled:
			self.pressed, self.dragging = True, False
			self.press_y = self.last_y = event.globalPosition().y()
			self.drag_velocity = 0.0
			self.drag_clock.start()
			event.accept()
		else:
			super().mousePressEvent(event)

	def mouseMoveEvent(self, event):
		if not self.pressed:
			super().mouseMoveEvent(event)
			return
		y = event.globalPosition().y()
		if not self.dragging and abs(y - self.press_y) >= 3:
			self.dragging = True
		if self.dragging:
			delta = y - self.last_y
			self.drag_velocity = delta * 1000 / max(1, self.drag_clock.restart())
			self.last_y = y
			if delta:
				self.dragged.emit(delta)
		event.accept()

	def mouseReleaseEvent(self, event):
		if event.button() == Qt.LeftButton and self.pressed:
			self.pressed = False
			if self.dragging:
				self.dragging = False
				self.dragFinished.emit(release_velocity(self.drag_velocity, self.drag_clock))
			event.accept()
		else:
			super().mouseReleaseEvent(event)


class MarqueeTitle(QLabel):
	"""Single-line track title, with a slow loop only when it overflows."""

	def __init__(self, cover=None):
		super().__init__()
		self.cover = cover
		self.anchored = True  # the title keeps the full-size case's width while a drag shrinks the case
		self.offset = 0.0
		self.pause_remaining = 1.2
		self.clock = QElapsedTimer()
		self.timer = QTimer(self)
		self.timer.setInterval(33)
		self.timer.timeout.connect(self.advance)
		self.setSizePolicy(QSizePolicy.Ignored, QSizePolicy.Fixed)

	def sizeHint(self):
		return QSize(0, self.fontMetrics().height() + 4)

	def setText(self, text):
		super().setText(text)
		self.restart()

	def span(self):
		if self.cover is None or self.cover.pixmap().isNull() or self.cover.width() <= 0:
			return 0.0, float(self.width())
		left, right = self.cover.widest_case_span() if self.anchored else self.cover.case_span()
		origin = self.mapFromGlobal(self.cover.mapToGlobal(QPoint())).x()
		left, right = max(0.0, left + origin), min(float(self.width()), right + origin)
		return (left, right) if right - left > 8 else (0.0, float(self.width()))

	def overflows(self):
		left, right = self.span()
		return self.fontMetrics().horizontalAdvance(self.text()) > right - left

	def restart(self):
		self.offset = 0.0
		self.pause_remaining = 1.2
		self.clock.start()
		self.span_changed()

	def span_changed(self):
		if self.isVisible() and self.overflows():
			if not self.timer.isActive():
				self.clock.start()
				self.timer.start()
		else:
			self.timer.stop()
			self.offset = 0.0
		self.update()

	def advance(self):
		seconds = self.clock.restart() / 1000
		if self.pause_remaining > 0:
			self.pause_remaining -= seconds
			return
		width = self.fontMetrics().horizontalAdvance(self.text())
		self.offset += seconds * 20
		if self.offset >= width + 40:
			self.offset = 0.0
			self.pause_remaining = 1.2
		self.update()

	def resizeEvent(self, event):
		super().resizeEvent(event)
		self.restart()

	def showEvent(self, event):
		super().showEvent(event)
		self.restart()

	def hideEvent(self, event):
		self.timer.stop()
		super().hideEvent(event)

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setPen(QColor(QApplication.instance().property('secondaryTextColor') or '#d0dce2'))
		left, right = self.span()
		painter.setClipRect(QRectF(left, 0, right - left, self.height()))
		y = (self.height() - self.fontMetrics().height()) / 2 + self.fontMetrics().ascent()
		painter.drawText(QPointF(left - self.offset, y), self.text())
		width = self.fontMetrics().horizontalAdvance(self.text())
		if width > right - left:
			painter.drawText(QPointF(left + width + 40 - self.offset, y), self.text())


class AlbumOverlay(QWidget):
	dismissed = Signal()

	def mouseReleaseEvent(self, event):
		if event.button() == Qt.LeftButton:
			self.dismissed.emit()
			event.accept()
		else:
			super().mouseReleaseEvent(event)


class AlbumScaleIcon(QWidget):
	"""Small and large jewel cases identify the album-size slider."""

	def __init__(self, parent=None):
		super().__init__(parent)
		self.setFixedSize(36, 26)
		self.setAccessibleName('Album size: small to large CD cases')
		self.setToolTip('Change album size')

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		app = QApplication.instance()
		color = QColor(app.property('themeBackgroundAccent') or app.property('textColor') or '#ffffff')
		painter.setPen(QPen(color, 1.5))
		for rect in (QRectF(1, 12, 12.5, 11), QRectF(16, 6, 19.3, 17)):
			spine = rect.left() + rect.width() * .2
			painter.setBrush(Qt.NoBrush)
			painter.drawRoundedRect(rect, 1.5, 1.5)
			painter.save()
			painter.setClipRect(QRectF(rect.left() - 1, rect.top() - 1, spine - rect.left() + 1, rect.height() + 2))
			painter.setBrush(color)
			painter.drawRoundedRect(rect, 1.5, 1.5)
			painter.restore()
			painter.drawLine(QPointF(spine, rect.top()), QPointF(spine, rect.bottom()))


class FolderModel(QFileSystemModel):
	"""The folder tree uses names and disclosure arrows without system icons."""

	def data(self, index, role=Qt.DisplayRole):
		if role == Qt.DecorationRole:
			return None
		return super().data(index, role)


class FolderNameDelegate(QStyledItemDelegate):
	def paint(self, painter, option, index):
		plain = QStyleOptionViewItem(option)
		plain.state &= ~(QStyle.State_Selected | QStyle.State_HasFocus | QStyle.State_MouseOver)
		search = getattr(self.parent(), 'search', None)
		matched = search is not None and search.is_match(index)
		if matched:
			plain.rect = plain.rect.adjusted(0, 0, -WIGGLE_WIDTH, 0)
		super().paint(painter, plain, index)
		if matched:
			text = QStyleOptionViewItem(plain)
			self.initStyleOption(text, index)
			rect = self.parent().style().subElementRect(QStyle.SE_ItemViewItemText, text, self.parent())
			shown = text.fontMetrics.elidedText(text.text, Qt.ElideRight, rect.width() - 4)
			end = rect.left() + 2 + min(rect.width() - 4, text.fontMetrics.horizontalAdvance(shown))
			painter.save()
			painter.setRenderHint(QPainter.Antialiasing)
			painter.setPen(QPen(QColor(QApplication.instance().property('themeAccent') or GRASS_GREEN),
								2.5, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
			painter.setBrush(Qt.NoBrush)
			painter.drawPath(wiggle_path(end + 4, rect.center().y() + 1, WIGGLE_WIDTH - 6, search.phase()))
			painter.restore()
		if self.parent().selectionModel().isSelected(index):
			text = QStyleOptionViewItem(plain)
			self.initStyleOption(text, index)
			rect = self.parent().style().subElementRect(QStyle.SE_ItemViewItemText, text, self.parent())
			width = min(rect.width() - 4, text.fontMetrics.horizontalAdvance(text.text))
			if width > 0:
				y = min(option.rect.bottom() - 2, rect.center().y() + text.fontMetrics.height() / 2 + 1)
				left = rect.right() - width - 2 if text.direction == Qt.RightToLeft else rect.left() + 2
				paint_underline(painter, left, width, y)


BROWSER_PADDING = 16
ANDROID_SETTINGS_BUTTON_WIDTH = 44
BROWSER_SEARCH_GAP = 8
BROWSER_MIN_HEIGHT = 70
NARROW_WINDOW_WIDTH = 540
ALBUM_PAGE_SIDE = 16
ALBUM_ROOM_SHRINK_WIDTH = 950
MIN_ALBUM_SIDE_ROOM = 4
FOLDER_SCROLLBAR_MIN_HEIGHT = 120
HEADER_PANEL_SIDE_PADDING = 12
HEADER_PANEL_PADDING = CONTROL_HEADROOM
HEADER_ROOM_ABOVE_BASE = BUTTON_SHADOW + CONTROL_HEADROOM
# How far the scrollbar's empty right edge may reach under the folder rows.
BROWSER_SCROLLBAR_TUCK = 11


class FolderBrowser(QTreeView):
	def __init__(self, parent=None):
		super().__init__(parent)
		self.setVerticalScrollMode(QTreeView.ScrollPerPixel)
		self.folders_hidden = False
		self.scroll_target = 0
		self.wheel_steps = WheelSteps()
		self.scroll_animation = QVariantAnimation(self)
		self.scroll_animation.setDuration(240)
		self.scroll_animation.setEasingCurve(QEasingCurve.OutCubic)
		self.scroll_animation.valueChanged.connect(lambda value: self.verticalScrollBar().setValue(round(value)))
		self.verticalScrollBar().sliderPressed.connect(self.scroll_animation.stop)
		self.verticalScrollBar().actionTriggered.connect(self.scroll_animation.stop)
		self.padding_style = None
		self.well_offset = (0, 0, 0)
		self.top_padding = BROWSER_PADDING
		self.search_bar = FolderSearchBar(self, transport_icon)
		self.search = FolderSearch(self)
		self.search_bar.queryChanged.connect(self.search.set_query)
		self.search_bar.progressChanged.connect(lambda _: self.update_padding())
		self.side_bar = None
		if not running_on_android():
			self.side_bar = QScrollBar(Qt.Vertical, self)
			self.side_bar.setAccessibleName('Scroll folders')
			self.setVerticalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
			inner = self.verticalScrollBar()
			inner.rangeChanged.connect(self.sync_side_bar)
			inner.valueChanged.connect(self.side_bar.setValue)
			self.side_bar.valueChanged.connect(inner.setValue)
			self.side_bar.sliderPressed.connect(self.scroll_animation.stop)
			self.side_bar.actionTriggered.connect(self.scroll_animation.stop)
		self.update_padding()
		self.sync_side_bar()

	def scroll_bar(self):
		return self.side_bar or self.verticalScrollBar()

	def sync_side_bar(self, minimum=None, maximum=None):
		if self.side_bar is None:
			return
		inner = self.verticalScrollBar()
		with QSignalBlocker(self.side_bar):
			if inner.maximum() > inner.minimum():
				self.side_bar.setRange(inner.minimum(), inner.maximum())
				self.side_bar.setPageStep(inner.pageStep())
			else:
				# Qt hides the handle of an empty range; a one-step range under a huge page makes it fill the track.
				self.side_bar.setRange(0, 1)
				self.side_bar.setPageStep(1_000_000)
			self.side_bar.setSingleStep(inner.singleStep())
			self.side_bar.setValue(inner.value())
		self.place_overlays()

	def side_bar_width(self):
		return self.side_bar.sizeHint().width() - CONTROL_HEADROOM - BROWSER_SCROLLBAR_TUCK if self.side_bar is not None else 0

	def set_top_padding(self, padding):
		if padding != self.top_padding:
			self.top_padding = padding
			self.update_padding()

	def search_reserve(self):
		return self.search_bar.face_height() + BROWSER_SEARCH_GAP

	def current_well_offset(self):
		"""How far the floor's left and right edges and its top shift in perspective. Each side edge is seen from
		where it sits, so a list spanning the middle of the window shows both side walls."""
		depth = surface_depth()
		left = control_offset(self, QRectF(0, 0, 0, self.height()), depth)
		right = control_offset(self, QRectF(self.width(), 0, 0, self.height()), depth)
		return round(left.x()), round(right.x()), round(left.y())

	def well_rect(self):
		"""The folder list's opening in the panel face; its floor stays at zero thickness, offset into the opening."""
		left_dx, right_dx, dy = self.well_offset
		return QRectF(self.viewport().geometry()).adjusted(-max(left_dx, 0), -dy, max(-right_dx, 0), 0)

	def floor_rect(self, well):
		left_dx, right_dx, dy = self.well_offset
		return well.adjusted(left_dx, dy, right_dx, dy)

	def update_padding(self):
		self.well_offset = self.current_well_offset()
		left_dx, right_dx, dy = self.well_offset
		left = BROWSER_PADDING + self.side_bar_width()
		# The closed search button rests in the scrollbar's strip; without that strip it would cover the first folder.
		opened = self.search_bar.progress if self.side_bar_width() else 1.0
		top = self.top_padding + round(self.search_reserve() * opened)
		style = (f'QTreeView#fileBrowser {{ padding: {top + dy}px {BROWSER_PADDING + max(-right_dx, 0)}px 14px '
				f'{left + max(left_dx, 0)}px; }}')
		if style != self.padding_style:
			self.padding_style = style
			# A new stylesheet hands widgets back the palette they had before it, which on Android is the
			# system's; keep the live theme colors set on the browser and its parts instead.
			kept = [(widget, widget.palette(), widget.autoFillBackground(), widget.testAttribute(Qt.WA_StyledBackground))
					for widget in (self, *self.findChildren(QWidget)) if widget.testAttribute(Qt.WA_SetPalette)]
			self.setStyleSheet(style)
			for widget, palette, autofill, styled in kept:
				widget.setPalette(palette)
				widget.setAutoFillBackground(autofill)
				widget.setAttribute(Qt.WA_StyledBackground, styled)
		self.place_overlays()

	def place_overlays(self):
		if not hasattr(self, 'search_bar'):
			return
		height = self.search_bar.preferred_height()
		top = self.top_padding - BUTTON_SHADOW - CONTROL_HEADROOM
		bar_left = BROWSER_PADDING - CONTROL_HEADROOM
		strip = self.side_bar is not None
		viewport = self.well_rect().toRect()
		if strip:
			# The closed button's face centers over the scrollbar; both faces are centered at zero thickness,
			# so changing Thickness only extrudes them and never pulls them apart.
			bar_left = round(viewport.left() / 2 - self.search_bar.collapsed_width() / 2)
		self.search_bar.setGeometry(bar_left, top, max(1, self.width() - bar_left - BROWSER_PADDING + CONTROL_HEADROOM), height)
		self.search_bar.raise_()
		if strip:
			width = self.side_bar.sizeHint().width()
			self.side_bar.resize(width, viewport.height())
			# Center the visible track in the dark strip left of the folder list.
			option = QStyleOptionSlider()
			self.side_bar.initStyleOption(option)
			groove = QRectF(self.side_bar.style().subControlRect(QStyle.CC_ScrollBar, option, QStyle.SC_ScrollBarGroove, self.side_bar))
			left = round(viewport.left() / 2 - groove.center().x())
			# The closed search button sits in the same strip, so the scrollbar starts below where its face rests at
			# zero thickness; a thicker face only rises.
			below_search = self.top_padding + self.search_bar.face_height() + BUTTON_SHADOW + BROWSER_SEARCH_GAP
			bar_top = max(viewport.top(), below_search)
			# The handle face stops above the widget by the groove margin and a headroom; run the widget that far past the list.
			below_face = round(self.side_bar.height() - groove.bottom()) + CONTROL_HEADROOM
			bar_height = max(1, viewport.bottom() + 1 + below_face - bar_top)
			self.side_bar.setGeometry(left, bar_top, width, bar_height)
			self.side_bar.setMask(QRegion(0, 0, max(1, viewport.left() - left), bar_height))
			# Room for a usable scrollbar is asked of the column; where even that isn't there, a stub would only be cut off.
			usable = max(BROWSER_MIN_HEIGHT, below_search + FOLDER_SCROLLBAR_MIN_HEIGHT + self.height() - viewport.bottom())
			if self.minimumHeight() != usable:
				self.setMinimumHeight(usable)
			roomy = bar_height >= FOLDER_SCROLLBAR_MIN_HEIGHT
			if roomy == self.side_bar.isHidden():
				self.side_bar.setVisible(roomy)

	def resizeEvent(self, event):
		super().resizeEvent(event)
		self.place_overlays()

	@staticmethod
	def list_color():
		return QColor(QApplication.instance().property('themeBackground') or BUILDING_GRAY).darker(WELL_SHADE)

	def event(self, event):
		handled = super().event(event)
		if event.type() == QEvent.Paint:
			if self.current_well_offset() != self.well_offset:
				QTimer.singleShot(0, self.update_padding)
			# The walls of the sunken folder list, visible where the floor sits below the opening's rim.
			well = self.well_rect()
			painter = QPainter(self)
			painter.setRenderHint(QPainter.Antialiasing)
			painter.setPen(Qt.NoPen)
			panel = QColor(QApplication.instance().property('themeBackground') or BUILDING_GRAY)
			painter.setBrush(panel.darker(WELL_WALL_SHADE))
			radius = corner_radius(8, well.width(), well.height())
			painter.drawRoundedRect(well, radius, radius)
			painter.end()
		return handled

	def paintEvent(self, event):
		# The folder list's floor is the normal background, rounded like the panel around it and clipped by the rim.
		painter = QPainter(self.viewport())
		painter.setRenderHint(QPainter.Antialiasing)
		painter.setPen(Qt.NoPen)
		well = self.well_rect().translated(-QPointF(self.viewport().pos()))
		floor = self.floor_rect(well)
		radius = corner_radius(8, well.width(), well.height())
		rim = QPainterPath()
		rim.addRoundedRect(well, radius, radius)
		painter.setClipPath(rim)
		painter.setBrush(self.list_color())
		painter.drawRoundedRect(floor, radius, radius)
		painter.setClipping(False)
		# The edge halftone is drawn before this paint event, so it goes back on top of the new background.
		paint_scroll_background(painter, self.viewport())
		painter.end()
		if not self.folders_hidden:
			super().paintEvent(event)

	def show_folders(self):
		if self.folders_hidden:
			self.folders_hidden = False
			self.viewport().update()

	def updateGeometries(self):
		super().updateGeometries()
		if hasattr(self, 'search_bar'):
			self.place_overlays()

	def row_top(self, value):
		index = self.indexAt(QPoint(1, 1))
		row = max(1, self.rowHeight(index) if index.isValid() else self.sizeHintForRow(0))
		bar = self.verticalScrollBar()
		return max(bar.minimum(), min(bar.maximum(), round(value / row) * row))

	def mousePressEvent(self, event):
		if event.button() == Qt.RightButton:
			event.accept()
			return
		super().mousePressEvent(event)

	def wheelEvent(self, event):
		if event.pixelDelta().y():
			distance = event.pixelDelta().y()
		elif event.angleDelta().y():
			steps = self.wheel_steps.add(event.angleDelta().y())
			row_height = max(1, self.sizeHintForRow(0))
			distance = steps * row_height * QApplication.wheelScrollLines()
		else:
			super().wheelEvent(event)
			return
		if distance:
			bar = self.verticalScrollBar()
			base = self.scroll_target if self.scroll_animation.state() == QVariantAnimation.Running else bar.value()
			self.scroll_target = self.row_top(self.row_top(base) - distance)
			self.scroll_animation.stop()
			self.scroll_animation.setStartValue(float(bar.value()))
			self.scroll_animation.setEndValue(float(self.scroll_target))
			self.scroll_animation.start()
		event.accept()

	def keyPressEvent(self, event):
		self.scroll_animation.stop()
		super().keyPressEvent(event)

	def setRootIndex(self, index):
		self.scroll_animation.stop()
		self.wheel_steps.reset()
		changed = index != self.rootIndex()
		if changed and hasattr(self, 'search'):
			self.search_bar.set_expanded(False, animate=False)
			self.search.invalidate()
		super().setRootIndex(index)

	def drawRow(self, painter, option, index):
		plain = QStyleOptionViewItem(option)
		plain.showDecorationSelected = False
		plain.state &= ~(QStyle.State_Selected | QStyle.State_HasFocus | QStyle.State_MouseOver)
		super().drawRow(painter, plain, index)

	def setModel(self, model):
		super().setModel(model)
		model.directoryLoaded.connect(lambda _: self.viewport().update())
		model.directoryLoaded.connect(self.search.directory_loaded)
		model.rowsInserted.connect(lambda parent, first, last: self.search.filter_rows(parent) if self.search.active else None)

	def drawBranches(self, painter, rect, index):
		model = self.model()
		if model.canFetchMore(index):
			model.fetchMore(index)
		has_children = model.rowCount(index) > 0
		selected = self.selectionModel().isSelected(index)
		if selected:
			painter.save()
			painter.setClipRect(rect, Qt.IntersectClip)
			painter.fillRect(rect, self.list_color())
			paint_scroll_background(painter, self.viewport())
			painter.restore()
		if not has_children and not selected:
			return
		app = QApplication.instance()
		color = app.property('textColor') or '#d0dce2'
		arrow = transport_icon('play', color)
		painter.save()
		bounds = QRectF(rect)
		x = bounds.left() + self.indentation() / 2 if self.isRightToLeft() else bounds.right() - self.indentation() / 2
		painter.translate(x, bounds.center().y())
		painter.translate(0, -1)
		if self.isExpanded(index):
			painter.rotate(90)
		elif self.isRightToLeft():
			painter.rotate(180)
		if has_children:
			arrow.paint(painter, -8, -8, 16, 16)
		painter.restore()


class TimelineSlider(QSlider):
	"""Seek slider with an elapsed-time overlay that leaves dragging intact."""

	def wheelEvent(self, event):
		event.ignore()

	seekRequested = Signal(int)

	def __init__(self):
		super().__init__(Qt.Horizontal)
		self.setObjectName('timeline')
		self.setAccessibleName('Playback position')
		self.groove_height = 0
		self.set_groove_height(TRANSPORT_SKIP_HEIGHT)
		self.click_seeking = False
		self.fade_colors = None
		self.knob = accent_knob(QApplication.instance().property('themeAccent') or GRASS_GREEN,
								QApplication.instance().property('buttonFill') or '#f7f5f1')

	def set_groove_height(self, height):
		height = max(12, int(height))
		if height == self.groove_height:
			return
		self.groove_height = height
		self.setMinimumHeight(height + 28)
		self.setStyleSheet(f'''
QSlider#timeline::groove:horizontal {{ height: {height}px; }}
QSlider#timeline::handle:horizontal {{ width: {height + 28}px; height: {height + 16}px; margin: -14px 0 -2px 0; border: none; background: transparent; }}
''')
		self.updateGeometry()
		self.update()

	def seek_to_point(self, point):
		option = QStyleOptionSlider()
		self.initStyleOption(option)
		handle = self.style().subControlRect(QStyle.CC_Slider, option, QStyle.SC_SliderHandle, self)
		span = max(1, self.width() - handle.width())
		position = max(0, min(span, round(point.x() - handle.width() / 2)))
		value = QStyle.sliderValueFromPosition(self.minimum(), self.maximum(), position, span, option.upsideDown)
		self.setValue(value)
		return value

	def mousePressEvent(self, event):
		if event.button() == Qt.LeftButton:
			self.click_seeking = True
			self.setFocus(Qt.MouseFocusReason)
			self.setSliderDown(True)
			self.seekRequested.emit(self.seek_to_point(event.position()))
			event.accept()
		else:
			super().mousePressEvent(event)

	def mouseMoveEvent(self, event):
		if self.click_seeking:
			self.seek_to_point(event.position())
			event.accept()
		else:
			super().mouseMoveEvent(event)

	def mouseReleaseEvent(self, event):
		if self.click_seeking and event.button() == Qt.LeftButton:
			value = self.seek_to_point(event.position())
			self.seekRequested.emit(value)
			self.click_seeking = False
			self.setSliderDown(False)
			event.accept()
		else:
			super().mouseReleaseEvent(event)

	def timestamp_path(self):
		font = QFont(self.font())
		font.setPixelSize(int(QApplication.instance().property('timelineFontSize') or NUMERIC_DEFAULTS['timeline_font_size']))
		path = QPainterPath()
		path.setFillRule(Qt.WindingFill)
		path.addText(0, 0, font, time_text(self.value() / 1000))
		path.translate(QRectF(self.rect()).center() - path.boundingRect().center())
		return path

	def colors(self):
		if self.fade_colors is not None:
			return self.fade_colors
		app = QApplication.instance()
		return timeline_colors(app.property('themeBackground') or BUILDING_GRAY,
							app.property('themeAccent') or TIMELINE_COLOR,
							app.property('themeBackgroundAccent'))

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		option = QStyleOptionSlider()
		self.initStyleOption(option)
		handle = self.style().subControlRect(QStyle.CC_Slider, option, QStyle.SC_SliderHandle, self)
		knob_width = max(1, min(handle.width() - 2 * CONTROL_HEADROOM, handle.height() - CONTROL_HEADROOM))
		inset = (handle.width() - knob_width) / 2
		groove = QRectF(inset, (self.height() - self.groove_height) / 2, max(1, self.width() - 2 * inset), self.groove_height)
		clip = QPainterPath()
		radius = corner_radius(self.groove_height / 2, groove.width(), groove.height())
		clip.addRoundedRect(groove, radius, radius)
		painter.save()
		painter.setClipPath(clip)
		unfilled_color, progress_color, filled_text, unfilled_text = self.colors()
		painter.fillRect(groove, unfilled_color)
		fill = QRectF(groove)
		if option.upsideDown:
			fill.setLeft(handle.center().x())
		else:
			fill.setRight(handle.center().x())
		painter.fillRect(fill, progress_color)
		painter.restore()
		text_path = self.timestamp_path()
		painter.save()
		painter.setClipRect(QRectF(self.rect()).intersected(fill))
		painter.fillPath(text_path, filled_text)
		painter.restore()
		painter.save()
		unfilled = QRectF(groove)
		if option.upsideDown:
			unfilled.setRight(fill.left())
		else:
			unfilled.setLeft(fill.right())
		painter.setClipRect(unfilled)
		painter.fillPath(text_path, unfilled_text)
		painter.restore()
		# The timestamp sits over the fill, and the knob passes over it.
		self.knob.paint(painter, handle)
		painter.end()


class DiscEjectButton(QToolButton):
	"""A real keyboard-accessible eject button without a selection fill."""
	def paintEvent(self, event):
		painter = QPainter(self)
		color = QApplication.instance().property('themeBackgroundAccent') or '#cfe10e'
		if not self.isEnabled():
			painter.setOpacity(.4)
		icon = transport_icon('eject', color)
		icon.paint(painter, self.rect().adjusted(5, 5, -5, -5))
		if self.underMouse() or self.hasFocus():
			painter.setPen(QPen(QColor(QApplication.instance().property('themeAccent') or GRASS_GREEN), 3))
			painter.drawLine(5, self.height() - 3, self.width() - 5, self.height() - 3)


class DiscDriveDelegate(QStyledItemDelegate):
	def paint(self, painter, option, index):
		app = QApplication.instance()
		painter.save()
		painter.setFont(option.font)
		painter.setPen(QColor(app.property('textColor') or '#ffffff'))
		icon = QRectF(option.rect.left() + 2, option.rect.center().y() - 9, 18, 18)
		app.windowIcon().paint(painter, icon.toRect())
		text = option.rect.adjusted(28, 0, -36, 0)
		title = option.fontMetrics.elidedText(str(index.data()), Qt.ElideRight, text.width())
		painter.drawText(text, Qt.AlignVCenter | Qt.AlignLeft, title)
		if option.state & QStyle.State_Selected:
			width = min(text.width(), option.fontMetrics.horizontalAdvance(title))
			y = min(text.bottom() - 2, text.center().y() + option.fontMetrics.height() / 2 + 1)
			paint_underline(painter, text.left(), width, y)
		painter.restore()


class DiscDriveList(QListWidget):
	ejectRequested = Signal(str)

	def __init__(self, parent):
		super().__init__(parent)
		self.buttons = {}
		self.setObjectName('opticalDiscs')
		self.setAccessibleName('Disc Drive')
		self.setHorizontalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
		self.setItemDelegate(DiscDriveDelegate(self))
		self.setStyleSheet('''QListWidget#opticalDiscs { background: transparent; border: none; padding: 5px; outline: none; }
QListWidget#opticalDiscs::item { padding: 0; border: none; background: transparent; }
QListWidget#opticalDiscs::item:selected, QListWidget#opticalDiscs::item:hover { background: transparent; }''')

	def sync_buttons(self):
		for button in self.buttons.values():
			button.deleteLater()
		self.buttons = {}
		for row in range(self.count()):
			root = self.item(row).data(Qt.UserRole)
			button = DiscEjectButton(self.viewport())
			button.setStyleSheet('background: transparent; border: none;')
			button.setAccessibleName('Eject Disc Drive ' + str(Path(root).drive))
			button.setToolTip('Pause and eject disc')
			button.setFocusPolicy(Qt.StrongFocus)
			button.pressed.connect(play_button_sound)
			button.clicked.connect(lambda checked=False, root=root: self.ejectRequested.emit(root))
			self.buttons[root] = button
		self.position_buttons()

	def position_buttons(self):
		if not hasattr(self, 'buttons'):
			return
		for row in range(self.count()):
			button = self.buttons.get(self.item(row).data(Qt.UserRole))
			if button is None:
				continue
			rect = self.visualItemRect(self.item(row))
			size = min(28, rect.height())
			button.setGeometry(self.viewport().width() - size - 2, rect.center().y() - size // 2, size, size)
			button.setVisible(rect.intersects(self.viewport().rect()))

	def resizeEvent(self, event):
		super().resizeEvent(event)
		self.position_buttons()

	def scrollContentsBy(self, dx, dy):
		super().scrollContentsBy(dx, dy)
		self.position_buttons()


class DiscDrivePanel(QWidget):
	"""Clip the drive rows as they slide out above the folder browser."""
	def __init__(self):
		super().__init__()
		self.list = DiscDriveList(self)
		self.animation = QVariantAnimation(self)
		self.animation.setDuration(280)
		self.animation.setEasingCurve(QEasingCurve.OutCubic)
		self.animation.valueChanged.connect(lambda value: self.setFixedHeight(round(value)))
		self.animation.finished.connect(lambda: self.setVisible(self.height() > 0))
		self.content_height = 0
		self.setFixedHeight(0)
		self.hide()

	def reveal(self, height):
		self.animation.stop()
		self.content_height = max(height, self.content_height if height == 0 else 0)
		start = self.height() if self.isVisible() else 0
		self.show()
		self.animation.setStartValue(start)
		# Open, the drawer also holds its panel's body, so the face below the rows keeps every row.
		self.animation.setEndValue(height + round(raised_surface_face(self, QRectF(0, 0, self.width(), height))[1].y()) if height else 0)
		self.animation.start()
		self.arrange()

	def arrange(self):
		# The rows ride on the raised panel's face, like everything else on the sidebar's panels.
		face, _ = raised_surface_face(self, QRectF(self.rect()))
		self.list.setGeometry(round(face.left()), round(face.bottom()) - self.content_height, round(face.width()), self.content_height)
		self.list.position_buttons()

	def resizeEvent(self, event):
		super().resizeEvent(event)
		self.arrange()

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		paint_raised_surface(painter, self, QRectF(self.rect()),
							QColor(QApplication.instance().property('themeBackground') or BUILDING_GRAY))


class ThemePreparer(QThread):
	"""Work out album colors ahead of time so opening an album does not pause the interface."""
	ready = Signal(object, object)

	def __init__(self, jobs, parent):
		super().__init__(parent)
		self.jobs = jobs

	def run(self):
		for job in self.jobs:
			if self.isInterruptionRequested():
				return
			self.ready.emit(job, artwork_theme_colors(*job))


class Scanner(QThread):
	result = Signal(object, object)
	progress = Signal(int)
	failed = Signal(str)

	def __init__(self, folder, parent):
		super().__init__(parent)
		self.folder = folder
		self.cache_path = library_cache_path(parent.settings)
		self.disc = parent.optical_discs.get(str(Path(folder))) if hasattr(parent, 'optical_discs') else None

	def run(self):
		try:
			last_progress = 0
			def progress(count):
				nonlocal last_progress
				now = time.monotonic()
				if now - last_progress >= .1:
					self.progress.emit(count)
					last_progress = now
			albums, skipped = scan_library(self.folder, self.isInterruptionRequested, progress, cache_path=self.cache_path)
			if self.disc is not None and self.disc.audio and not self.isInterruptionRequested():
				album = audio_album(self.disc, self.cache_path.parent, self.isInterruptionRequested)
				if album is not None:
					albums.insert(0, album)
			if not self.isInterruptionRequested():
				self.result.emit(albums, skipped)
		except Exception as error:
			self.failed.emit(str(error))


NOW_PLAYING_FLICK_SPEED = 900
NOW_PLAYING_SNAP_SHUT = 100  # let go with the case this short or shorter (px), and it glides shut
FLICK_HOLD_MS = 80  # holding still this long before letting go cancels a flick
HEADING_FLATTEN = .75  # the NOW PLAYING strip above the case, as a share of its natural height
# A music folder that can't be reached (a sleeping or offline network share) is tried again after
# this long, doubling each time up to the longest.
LIBRARY_RETRY_FIRST = 5000
LIBRARY_RETRY_LONGEST = 60000
THEME_COLOR_CACHE_SIZE = 64
THEME_PREPARE_DELAY_MS = 400
ANDROID_THEME_STEP_MS = 100
SETTINGS_PREPARE_DELAY_MS = 2500
SETTINGS_BUILD_SLICE_SECONDS = .006
VOLATILE_SETTINGS = {'browsing_state', 'window_geometry', 'sidebar_width', 'volume', 'settings_view_state'}
ANDROID_TRANSPORT_ROW_GAP = -8
PLAYBACK_STALL_MS = 1500
RECAP_CHECK_MS = 60_000
FILE_MANAGER_LABEL = 'Open in Windows Explorer' if sys.platform == 'win32' else 'Open in file manager'
ALBUM_BACKDROP_OPACITY = .2
ALBUM_SIZE_SLIDER_WIDTH = 140 + 2 * CONTROL_HEADROOM
GEOMETRY_EVENTS = frozenset((QEvent.Move, QEvent.Resize, QEvent.Show, QEvent.Hide))
BROWSING_EVENTS = frozenset((QEvent.Wheel, QEvent.MouseButtonPress, QEvent.KeyPress))
NOW_PLAYING_LANDING_SHARE = .9
FOLDER_RESTORE_LIMIT_MS = 2000
FOLDER_RESTORE_STEADY_TICKS = 3
WINDOW_MARGIN = 16
TRANSPORT_FRAME_GAP = 6
LIBRARY_GAP = 16


class PlayerWindow(QMainWindow):
	def __init__(self, settings=None):
		super().__init__()
		load_app_font()
		self.setWindowTitle(APP_NAME)
		self.resize(1400, 900)
		self.compact_mode = False
		self.header_top_gap = 0
		self.is_android = running_on_android()
		self.live_theme = False
		self.theme_renderer = None
		self.setMinimumSize(320, 320 if self.is_android else 600)
		self.settings = settings if settings is not None else create_app_settings()
		self.title_bars = WindowsTitleBars(self)
		window_frames().set_system_frame(self.settings.value(SYSTEM_FRAME_KEY, SYSTEM_FRAME_DEFAULT, type=bool))
		self.window_frame = use_app_frame(self)
		migrate_font_settings(self.settings)
		self.first_run_needed = needs_first_run(self.settings)
		if self.first_run_needed:
			apply_system_theme(self.settings)
		if not self.settings.value('artwork_theme_enabled', ARTWORK_THEME_DEFAULT, type=bool):
			selected = next((preset for preset in saved_color_themes(self.settings)
							if preset['id'] == self.settings.value('selected_color_theme', '')), None)
			if selected is not None:
				for key, value in selected['colors'].items():
					self.settings.setValue(key, value)
		palette = load_session_palette(self.settings)
		self.set_theme(str(self.settings.value('theme', THEME_DEFAULT)),
					palette['colors'] if palette else None, palette.get('artwork', False) if palette else None)
		self.albums = []
		self.queue = []
		self.queue_index = -1
		self.resume_scanner = None
		self.resume_position = None
		self.resume_play_requested = False
		self.resume_seek_scheduled = False
		self.scanners = set()
		self.generation = 0
		self.closing = False
		self.current_folder = None
		self.playing_from = None
		self.now_playing_album = None
		self.album_to_reveal = None
		try:
			self.browsing_state = json.loads(str(self.settings.value('browsing_state', '{}')))
			if not isinstance(self.browsing_state, dict):
				self.browsing_state = {}
		except (ValueError, TypeError):
			self.browsing_state = {}
		for key in ('browser_scroll', 'browser_horizontal', 'album_scroll'):
			self.browsing_state[key] = max(0, signed_setting_int(self.browsing_state.get(key, 0)))
		if not isinstance(self.browsing_state.get('expanded', []), list):
			self.browsing_state['expanded'] = []
		self.browsing_restore_attempts = 0
		self.browsing_restore_signature = None
		self.browsing_restore_stable = 0
		self.folder_restore_signature = None
		self.folder_restore_stable = 0
		self.browsing_restore_timer = QTimer(self)
		self.browsing_restore_timer.setSingleShot(True)
		self.browsing_restore_timer.setInterval(30)
		self.browsing_restore_timer.timeout.connect(self.restore_browsing_state)
		self.viewed_album = None
		self.theme_colors = OrderedDict()
		self.theme_preparer = None
		self.prepared_settings = None
		self.prepared_settings_values = None
		self.settings_prepare_timer = QTimer(self)
		self.settings_prepare_timer.setSingleShot(True)
		self.settings_prepare_timer.setInterval(SETTINGS_PREPARE_DELAY_MS)
		self.settings_prepare_timer.timeout.connect(self.prepare_settings)
		self.settings_build = None
		self.settings_build_timer = QTimer(self)
		self.settings_build_timer.setSingleShot(True)
		self.settings_build_timer.timeout.connect(self.continue_settings_build)
		self.theme_prepare_timer = QTimer(self)
		self.theme_prepare_timer.setSingleShot(True)
		self.theme_prepare_timer.setInterval(THEME_PREPARE_DELAY_MS)
		self.theme_prepare_timer.timeout.connect(self.prepare_visible_themes)
		self.optical_discs = {}
		self.disc_monitor = None
		self.pending_eject = None
		self.disc_ejector = None
		self.cd_request = 0
		self.cd_loading = False

		self.player = QMediaPlayer(self)
		self.audio = QAudioOutput(self)
		self.audio.setDevice(selected_output())
		self.player.setAudioOutput(self.audio)
		self.playback_shutdown = False
		QApplication.instance().aboutToQuit.connect(self.shutdown_playback)
		if self.is_android:
			# Android kills backgrounded apps without a close event, so save on the way out.
			QApplication.instance().applicationStateChanged.connect(self.save_on_background)
		self.media_devices = QMediaDevices(self)
		self.media_devices.audioOutputsChanged.connect(self.refresh_audio_output, Qt.QueuedConnection)
		self.player.positionChanged.connect(self.position_changed)
		self.player.durationChanged.connect(self.duration_changed)
		self.player.seekableChanged.connect(lambda seekable: self.seek.setEnabled(seekable and self.player.duration() > 0))
		self.player.seekableChanged.connect(lambda seekable: self.apply_resume_position())
		self.player.playbackStateChanged.connect(self.playback_changed)
		self.android_media = AndroidMedia(self)
		self.android_media.command.connect(self.media_command)
		self.desktop_media = LinuxMedia(self, self.player.position)
		self.desktop_media.command.connect(self.media_command)
		# Without a screen there is no desktop to show the controls, and test windows stay off the bus.
		if QApplication.platformName() != 'offscreen':
			self.desktop_media.start()
		self.player.positionChanged.connect(self.desktop_media.position_moved)
		self.player.playbackStateChanged.connect(self.sync_media)
		self.player.durationChanged.connect(self.sync_media)
		self.player.mediaStatusChanged.connect(self.media_status_changed)
		self.player.errorOccurred.connect(self.playback_error)
		self.play_tracker = PlayTracker(self.player, self.settings, self)
		self.recap_timer = QTimer(self)
		self.recap_timer.setInterval(RECAP_CHECK_MS)
		self.recap_timer.timeout.connect(self.show_pending_recap)

		root = QWidget()
		self.setCentralWidget(root)
		outer = QVBoxLayout(root)
		self.outer_layout = outer
		outer.setSizeConstraint(QLayout.SetNoConstraint)
		outer.setContentsMargins(WINDOW_MARGIN, WINDOW_MARGIN, WINDOW_MARGIN, 0 if self.is_android else 4)
		splitter = AdaptiveWorkspace()
		self.workspace = splitter
		splitter.sidebar_width = self.settings.value('sidebar_width', splitter.sidebar_width, type=int)
		outer.addWidget(splitter, 1)

		sidebar = QWidget()
		side = QVBoxLayout(sidebar)
		self.sidebar_layout = side
		side.setContentsMargins(0, 0, 0, 0)
		brand = ChunkyBrand(APP_NAME)
		self.brand = brand
		brand.setObjectName('brand')
		brand.setStyleSheet('background: transparent;')  # The window frame draws it on top of itself.
		side.addWidget(brand)
		self.disc_panel = DiscDrivePanel()
		self.disc_list = self.disc_panel.list
		self.disc_panel.animation.finished.connect(self.finish_disc_animation)
		self.disc_list.currentItemChanged.connect(self.select_optical_disc)
		self.disc_list.ejectRequested.connect(self.eject_optical_disc)
		side.addWidget(self.disc_panel)
		self.files = FolderModel(self)
		self.files.setFilter(QDir.AllDirs | QDir.NoDotAndDotDot | QDir.Drives)
		self.files.setReadOnly(True)
		self.files.setRootPath(QDir.rootPath())
		self.tree = FolderBrowser()
		self.tree.setObjectName('fileBrowser')
		self.tree.setIndentation(28)
		self.tree.setItemDelegate(FolderNameDelegate(self.tree))
		self.tree.setModel(self.files)
		self.tree.setContextMenuPolicy(Qt.CustomContextMenu)
		self.tree.customContextMenuRequested.connect(self.show_folder_menu)
		self.folder_menu = ThemedMenu(self.tree)
		self.folder_menu.setObjectName('folderContextMenu')
		self.open_folder_action = self.folder_menu.addAction(FILE_MANAGER_LABEL)
		self.open_folder_action.triggered.connect(lambda: self.open_in_file_manager(self.folder_menu_path))
		self.folder_menu_path = None
		self.files.directoryLoaded.connect(self.schedule_browsing_restore)
		if self.browsing_state.get('root'):
			self.tree.folders_hidden = True
			QTimer.singleShot(FOLDER_RESTORE_LIMIT_MS, self.tree.show_folders)
		self.tree.pressed.connect(self.cancel_browsing_restore)
		self.tree.scroll_bar().sliderPressed.connect(self.cancel_browsing_restore)
		self.tree.search_bar.expandedChanged.connect(lambda expanded: self.cancel_browsing_restore())
		self.tree.search_bar.expandedChanged.connect(lambda expanded: self.update_compact_navigation())
		for bar in (self.tree.verticalScrollBar(), self.tree.horizontalScrollBar()):
			bar.parentWidget().setObjectName('fileBrowserScrollBarContainer')
			bar.parentWidget().setAttribute(Qt.WA_StyledBackground, True)
		self.tree.setHeaderHidden(True)
		for column in range(1, self.files.columnCount()):
			self.tree.hideColumn(column)
		self.tree.selectionModel().currentChanged.connect(self.folder_selected)
		self.tree.clicked.connect(self.open_compact_folder)
		self.tree.setMinimumHeight(BROWSER_MIN_HEIGHT)
		browser_column = BrowserColumn(Qt.Vertical)
		self.browser_splitter = browser_column
		browser_column.setHandleWidth(0)
		show_frame_through(browser_column, 'browserColumn')
		browser_column.addWidget(self.tree)
		browser_column.setCollapsible(0, False)
		now_playing = NowPlayingPanel()
		self.now_playing = now_playing
		playing_layout = QVBoxLayout(now_playing.content)
		playing_layout.setContentsMargins(0, 0, 0, 0)
		playing_layout.setSpacing(2)
		self.cover = NowPlayingCover()
		self.cover.auto_height = False
		now_playing.cover = self.cover
		self.cover_layer = CaseLayer(self, self.cover)
		self.cover.setObjectName('cover')
		self.cover.clicked.connect(self.open_now_playing_album)
		self.cover.dragged.connect(self.drag_now_playing)
		self.cover.dragFinished.connect(self.settle_now_playing)
		self.sidebar_spacing = side.spacing()
		self.now_playing_heading = ArtworkHeading(self.cover, self.tree, self.sidebar_spacing)
		self.now_playing_heading.setObjectName('nowPlayingHeading')
		self.now_playing_heading.dragged.connect(self.drag_now_playing)
		self.now_playing_heading.dragFinished.connect(self.settle_now_playing)
		# The case and the heading are the grip in every layout, instead of a hidden splitter line.
		self.cover.drag_enabled = not self.is_android
		self.cover.setMouseTracking(True)  # its cursor tells the case (click) from the strip above it (drag)
		now_playing.heading = self.now_playing_heading
		self.now_playing_heading.drag_enabled = not self.is_android  # Android drags the whole panel by touch.
		playing_layout.addWidget(self.now_playing_heading)
		playing_layout.addWidget(self.cover)
		self.track_title = MarqueeTitle(self.cover)
		self.track_title.setObjectName('nowPlayingTitle')
		playing_layout.addWidget(self.track_title)
		browser_column.addWidget(now_playing)
		now_playing.geometryChanged.connect(self.restore_sidebar_split, Qt.QueuedConnection)
		now_playing.geometryChanged.connect(self.track_title.span_changed)
		now_playing.geometryChanged.connect(self.update_album_shortcut)
		now_playing.geometryChanged.connect(lambda: self.grid.viewport().update())
		self.split_animation = QVariantAnimation(self)
		self.split_animation.setDuration(180)
		self.split_animation.setEasingCurve(QEasingCurve.OutCubic)
		self.split_animation.valueChanged.connect(lambda height: self.set_now_playing_height(round(height)))
		self.split_animation.finished.connect(self.finish_now_playing_resize)
		self.pending_split_drag = 0.0
		self.split_drag_timer = QTimer(self)
		self.split_drag_timer.setSingleShot(True)
		self.split_drag_timer.setInterval(16)
		self.split_drag_timer.timeout.connect(self.apply_now_playing_drag)
		if self.is_android:
			now_playing.set_resizable(True)
			add_touch(now_playing, on_drag=self.drag_now_playing, on_drag_end=self.settle_now_playing)
		browser_column.installEventFilter(now_playing)
		browser_column.setStretchFactor(0, 1)
		browser_column.setStretchFactor(1, 0)
		side.addWidget(browser_column, 1)
		splitter.addWidget(sidebar)

		library_area = QWidget()
		self.library_area = library_area
		library_layout = QVBoxLayout(library_area)
		self.library_layout = library_layout
		splitter.addWidget(library_area)
		self.library_pages = QStackedWidget()
		library = QWidget()
		library.setObjectName('albumLibrary')
		library.setStyleSheet('QWidget#albumLibrary { background: transparent; }')
		self.library_pages.addWidget(library)
		self.library_opacity = QGraphicsOpacityEffect(library)
		self.library_opacity.setOpacity(1)
		library.setGraphicsEffect(self.library_opacity)
		content = QVBoxLayout(library)
		self.album_content = content
		content.setContentsMargins(0, 0, 0, 0)
		self.count_label = QLabel('No folder selected')
		self.count_label.setObjectName('muted')
		self.album_header = OverflowControls(self.count_label)
		header = self.album_header.controls
		self.album_scale_control = QWidget()
		self.album_scale_control.setStyleSheet('background: transparent;')
		self.album_scale_control.setSizePolicy(QSizePolicy.Maximum, QSizePolicy.Preferred)
		scale_layout = QHBoxLayout(self.album_scale_control)
		self.album_scale_layout = scale_layout
		scale_layout.setContentsMargins(0, CONTROL_HEADROOM, 0, 0)
		scale_layout.setSpacing(2)
		self.album_scale_icon = AlbumScaleIcon()
		scale_layout.addWidget(self.album_scale_icon)
		self.album_size = ThemeSlider()
		self.album_size.setAccessibleName('Album size')
		self.album_size.setRange(50, 150)
		self.album_size.setFixedWidth(ALBUM_SIZE_SLIDER_WIDTH)
		self.album_size.setProperty('preferredWidth', ALBUM_SIZE_SLIDER_WIDTH)
		self.album_size.setValue(int(self.settings.value('album_scale', NUMERIC_DEFAULTS['album_scale'])))
		self.album_size.valueChanged.connect(self.change_album_size)
		scale_layout.addWidget(self.album_size)
		header.addWidget(self.album_scale_control)
		self.sort_albums = ThemedComboBox()
		self.sort_albums.setAccessibleName('Sort albums')
		self.sort_albums.setMinimumWidth(160)
		self.sort_albums.setFixedHeight(44)
		for label, mode in (('Alphabetical', 'alphabetical'), ('Oldest', 'oldest'), ('Newest', 'newest'), ('Custom', 'custom')):
			self.sort_albums.addItem(label, mode)
		self.sort_albums.setCurrentIndex(max(0, self.sort_albums.findData(str(self.settings.value('album_sort', ALBUM_SORT_DEFAULT)))))
		self.sort_albums.currentIndexChanged.connect(self.change_album_sort)
		header.addWidget(self.sort_albums)
		self.settings_button = QPushButton()
		self.settings_button.clicked.connect(self.edit_theme_settings)
		if self.is_android:
			header.addWidget(self.settings_button)
		else:
			# On a computer it rests on the sidebar, right above the file browser's search button.
			self.settings_button.setParent(sidebar)
			self.settings_button.setProperty('centerFlatFace', True)
		self.settings_home = sidebar
		self.tidy_button = QPushButton('Tidy up')
		self.tidy_button.clicked.connect(lambda: self.grid.tidy_up())
		header.addWidget(self.tidy_button)
		if self.is_android:
			# Phones need the header space more than these two controls.
			self.album_scale_control.hide()
			self.sort_albums.setProperty('fitButtonTextLocally', True)
			self.album_header.flexible = self.sort_albums
			self.pinch_scale = NUMERIC_DEFAULTS['album_scale']
		else:
			self.album_header.flexible = self.album_size
		self.album_header_opacities = []
		# The fixed-size slider moves during resize; an opacity-effect source
		# cache can retain an old clipped area until the next hover repaint.
		# Its own painter handles dimming instead.
		fading_controls = [self.count_label, self.album_scale_icon, self.sort_albums, self.tidy_button]
		if self.is_android:
			fading_controls.append(self.settings_button)
		for control in fading_controls:
			opacity = QGraphicsOpacityEffect(control)
			opacity.setOpacity(1)
			control.setGraphicsEffect(opacity)
			self.album_header_opacities.append(opacity)
		# Keep the header accessible above both the grid and the track overlay.
		if self.is_android:
			# The open case slides over this header to leave more room for tracks.
			self.album_header.setParent(library_area)
		else:
			self.count_label.setStyleSheet('background: transparent;')
			self.count_label.setContentsMargins(0, CONTROL_HEADROOM, 0, 0)
			self.header_panel = None
			if self.window_frame is not None:
				# With the app's own frame, the header's controls sit in the title bar, which thickens to hold them.
				self.album_header.setStyleSheet('background: transparent;')
				self.window_frame.set_title_content(self.album_header)
				# The header's faces keep the same gap as the window buttons beside them.
				header.set_overlap(2 * CONTROL_HEADROOM + header.spacing() - TITLE_BUTTON_FACE_GAP)
				self.window_frame.titleHeightChanged.connect(self.fit_title_area)
				self.window_frame.title_bar.wrapChanged.connect(self.place_album_scale_icon)
				self.album_header.installEventFilter(self)
				self.album_header.arranged.connect(self.place_album_scale_icon)
			else:
				self.header_panel = HeaderPanel(self.album_header, library_area)
				self.header_panel.heightChanged.connect(self.place_album_header)
		library_layout.addWidget(self.library_pages, 1)
		self.arrange_title_area()
		self.grid = AlbumGrid()
		self.grid.setContextMenuPolicy(Qt.CustomContextMenu)
		self.grid.customContextMenuRequested.connect(self.show_album_metadata_menu)
		self.grid.itemPressed.connect(self.cancel_browsing_restore)
		self.grid.verticalScrollBar().sliderPressed.connect(self.cancel_browsing_restore)
		if self.is_android:
			for view in (self.tree, self.grid):
				QScroller.scroller(view.viewport()).stateChanged.connect(lambda state: self.cancel_browsing_restore())
			QScroller.scroller(self.grid.viewport()).stateChanged.connect(self.grid_scroll_state_changed)
			self.grid.track_row_snaps()
		else:
			for widget in (self.tree, self.grid, self.tree.viewport(), self.grid.viewport(),
						self.tree.scroll_bar(), self.tree.horizontalScrollBar(), self.grid.verticalScrollBar()):
				widget.installEventFilter(self)
		self.grid.setObjectName('albumGrid')
		self.grid.setStyleSheet('QListWidget#albumGrid { background: transparent; }')
		show_frame_through(self.grid.verticalScrollBar().parentWidget(), 'albumGridScrollBarContainer')
		self.album_scroll_bar = None
		if self.window_frame is not None:
			# Like the file browser's, the album scrollbar is its own widget, so it can rest centered on the frame's band.
			bar = QScrollBar(Qt.Vertical, self)
			bar.setAccessibleName('Scroll albums')
			bar.setProperty('scrollBarOnFrame', True)
			self.grid.setVerticalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
			inner = self.grid.verticalScrollBar()
			inner.rangeChanged.connect(self.sync_album_scroll_bar)
			inner.valueChanged.connect(bar.setValue)
			bar.valueChanged.connect(inner.setValue)
			bar.sliderPressed.connect(self.cancel_browsing_restore)
			self.grid.add_outside_scroll_bar(bar)
			self.album_scroll_bar = bar
			self.grid.installEventFilter(self)
			self.sync_album_scroll_bar()
		self.cover.lighting_source = self.grid.viewport()
		self.grid.orderChanged.connect(self.save_custom_order)
		self.case_icon_cache = OrderedDict()
		self.case_source_cache = OrderedDict()
		self.case_cache_bytes = {'icons': 0, 'sources': 0}
		self.case_prefetch_signature = None
		self.case_generation = 0
		self.case_prefetch_index_rows = {}
		self.case_loading_icons = {}
		self.case_loader = CaseLoader(prepare_case, self)
		self.case_loader.loaded.connect(self.case_loaded)
		self.case_repaint_timer = QTimer(self)
		self.case_repaint_timer.setSingleShot(True)
		self.case_repaint_timer.setInterval(16)
		self.case_repaint_timer.timeout.connect(self.grid.viewport().update)
		self.album_scale_timer = QTimer(self)
		self.album_scale_timer.setSingleShot(True)
		self.album_scale_timer.setInterval(33)
		self.album_scale_timer.timeout.connect(self.apply_album_size)
		self.album_size.sliderReleased.connect(self.apply_album_size)
		self.case_prefetch_rows = deque()
		self.case_prefetch_timer = QTimer(self)
		self.case_prefetch_timer.setSingleShot(True)
		self.case_prefetch_timer.timeout.connect(self.prefetch_album_icon)
		self.grid.verticalScrollBar().valueChanged.connect(self.schedule_icon_prefetch)
		self.grid.icon_provider = self.album_icon
		self.grid.sheen_key_provider = lambda row: str(self.albums[self.grid.item(row).data(Qt.UserRole)].folder)
		self.grid.album_away_provider = lambda index: 0 <= index < len(self.albums) and self.album_in_now_playing(self.albums[index])
		placeholder = QPixmap(CASE_PIXMAP_SIZE)
		placeholder.setDevicePixelRatio(3)
		placeholder.fill(Qt.transparent)
		self.case_placeholder = QIcon(placeholder)
		self.grid.set_cleaning(self.settings.value('i_like_cleaning', CLEANING_DEFAULT, type=bool))
		self.tidy_button.setVisible(self.grid.cleaning_enabled)
		self.grid.tidyStateChanged.connect(lambda tidying: self.update_album_header_controls())
		self.grid.setViewMode(QListView.IconMode)
		self.grid.setMovement(QListView.Free)
		self.grid.setResizeMode(QListView.Fixed)
		self.grid.setIconSize(QSize(328, 300))
		self.grid.setGridSize(QSize(354, 328))
		self.grid.set_hover_options(float(self.settings.value('hover_rotation', NUMERIC_DEFAULTS['hover_rotation'])),
									float(self.settings.value('hover_growth', NUMERIC_DEFAULTS['hover_growth'])),
									int(self.settings.value('album_horizontal_spacing', NUMERIC_DEFAULTS['album_horizontal_spacing'])),
									int(self.settings.value('album_vertical_spacing', NUMERIC_DEFAULTS['album_vertical_spacing'])),
									int(self.settings.value('hover_lift', NUMERIC_DEFAULTS['hover_lift'])))
		self.grid.setSpacing(10)
		self.grid.setWordWrap(True)
		self.grid.setUniformItemSizes(True)
		self.change_album_size(self.album_size.value())
		self.grid.itemActivated.connect(self.open_album)
		self.grid.itemClicked.connect(self.open_album)
		if self.is_android:
			add_touch(self.grid.viewport(), scrolls=True, on_pinch=self.pinch_albums, on_pinch_end=self.finish_album_pinch)
		content.addWidget(self.grid, 1)
		self.album_page = AlbumOverlay()
		self.album_page.setObjectName('albumOverlay')
		self.album_page.setStyleSheet('QWidget#albumOverlay { background: transparent; }')
		self.album_page.dismissed.connect(self.close_album)
		self.library_pages.addWidget(self.album_page)
		self.library_pages.layout().setStackingMode(QStackedLayout.StackAll)
		self.album_page.hide()
		album_layout = QVBoxLayout(self.album_page)
		album_layout.setContentsMargins(ALBUM_PAGE_SIDE, 0, 0, 0)
		self.album_presentation = AlbumPresentation()
		self.album_presentation.dismissed.connect(self.close_album)
		self.case_flights = {}
		album_layout.addWidget(self.album_presentation, 1)
		self.album_artwork = self.album_presentation.front
		self.album_artwork.lighting_source = self.grid.viewport()
		if self.is_android:
			add_touch(self.album_artwork)
		self.album_table = self.album_presentation.table
		self.album_table.setShowGrid(False)
		self.album_table.setAlternatingRowColors(False)
		self.album_table.setHorizontalHeaderLabels(['#', 'Title'])
		self.album_table.horizontalHeader().hide()
		self.album_table.verticalHeader().hide()
		self.album_table.setSelectionBehavior(QTableWidget.SelectRows)
		self.album_table.setSelectionMode(QTableWidget.SingleSelection)
		self.album_table.setEditTriggers(QTableWidget.NoEditTriggers)
		self.album_table.setContextMenuPolicy(Qt.CustomContextMenu)
		self.album_table.customContextMenuRequested.connect(self.show_track_metadata_menu)
		self.cover.setContextMenuPolicy(Qt.CustomContextMenu)
		self.cover.customContextMenuRequested.connect(self.show_playing_metadata_menu)
		self.album_artwork.setContextMenuPolicy(Qt.CustomContextMenu)
		self.album_artwork.customContextMenuRequested.connect(self.show_open_metadata_menu)
		self.album_presentation.album_title.setContextMenuPolicy(Qt.CustomContextMenu)
		self.album_presentation.album_title.customContextMenuRequested.connect(
			lambda position: self.show_open_metadata_menu(position, self.album_presentation.album_title))
		self.album_presentation.album_title.doubleClicked.connect(
			lambda: self.play_album(self.viewed_album, 0) if self.viewed_album else None)
		self.album_table.horizontalHeader().setSectionResizeMode(1, QHeaderView.Stretch)
		(self.album_table.cellClicked if self.is_android else self.album_table.cellDoubleClicked).connect(
			lambda row, column: self.play_album(self.viewed_album, row) if self.viewed_album else None)
		self.play = QPushButton('Play')
		self.play.setObjectName('play')
		self.play.setProperty('themeRole', 'highlight')
		self.play.setFixedHeight(TRANSPORT_PLAY_HEIGHT)
		self.play.clicked.connect(self.toggle_play)
		self.previous = QPushButton('Previous')
		self.previous.setObjectName('previous')
		self.previous.setFixedHeight(TRANSPORT_SKIP_HEIGHT)
		self.previous.clicked.connect(self.previous_track)
		self.seek = TimelineSlider()
		self.seek.setRange(0, 0)
		self.seek.setEnabled(False)
		self.seek.seekRequested.connect(self.player.setPosition)
		self.seek.seekRequested.connect(self.sync_media)
		self.next = QPushButton('Next')
		self.next.setObjectName('next')
		self.next.setFixedHeight(TRANSPORT_SKIP_HEIGHT)
		self.next.clicked.connect(self.next_track)
		self.album_button = QPushButton()
		self.album_button.setObjectName('openPlayingAlbum')
		self.album_button.setFixedHeight(TRANSPORT_SKIP_HEIGHT)
		self.album_button.clicked.connect(self.open_now_playing_album)
		self.volume = ThemeSlider()
		self.volume.setAccessibleName('Volume')
		self.volume.setRange(0, 100)
		self.volume.setFixedWidth(100 + 2 * CONTROL_HEADROOM)
		self.volume.setValue(int(self.settings.value('volume', VOLUME_DEFAULT)))
		self.volume.setToolTip(f'{self.volume.value()}%')
		self.volume.valueChanged.connect(lambda value: self.volume.setToolTip(f'{value}%'))
		self.audio.setVolume(volume_gain(self.volume.value()))
		self.volume.valueChanged.connect(lambda value: self.audio.setVolume(volume_gain(value)))
		QApplication.instance().setProperty('musicVolume', self.volume.value())
		self.volume.valueChanged.connect(lambda value: QApplication.instance().setProperty('musicVolume', value))
		self.volume.valueChanged.connect(self.sync_media)
		for button in (self.play, self.previous, self.next, self.album_button):
			button.setProperty('centerFlatFace', True)
		self.transport = ResponsiveTransport(self.play, self.previous, self.next, self.seek, self.volume, self.album_button)
		if self.is_android:
			self.transport.compact_row_gap = ANDROID_TRANSPORT_ROW_GAP
		else:
			self.transport.compact_volume = True
		self.workspace.mode_animation.valueChanged.connect(self.transport.set_mix)
		outer.addWidget(self.transport)
		# The containers let the window's own darker base, and the frame on it, show through.
		for widget, name in ((root, 'windowContent'), (splitter, 'workspace'), (sidebar, 'sidebar'),
							(library_area, 'libraryArea'), (self.library_pages, 'libraryPages'),
							(self.transport, 'transport')):
			show_frame_through(widget, name)
		if self.window_frame is not None:
			# The albums reach down to the frame, the sidebar keeps its side gap above it, and the media row sits
			# centered in the frame below.
			outer.setSpacing(TRANSPORT_FRAME_GAP)
			self.window_frame.set_footer(self.transport, TRANSPORT_FRAME_GAP)
			self.arrange_title_area()
		self.back_button = QPushButton('Back')
		self.back_button.setAccessibleName('Back to file browser')
		self.back_button.setProperty('centerFlatFace', True)
		self.back_button.clicked.connect(self.navigate_back)
		self.transport.set_back(self.back_button)
		self.back_action = QAction(self)
		self.back_action.setShortcut(QKeySequence('Back'))
		self.back_action.triggered.connect(self.navigate_back)
		self.back_action.setEnabled(False)
		self.addAction(self.back_action)
		self.escape_action = QAction(self)
		self.escape_action.setShortcut(QKeySequence('Esc'))
		self.escape_action.triggered.connect(self.navigate_back)
		self.escape_action.setEnabled(False)
		self.addAction(self.escape_action)
		self.update_transport_icons()
		self.set_controls()
		self.update_button_sizes()

		self.play_action = QAction(self)
		self.play_action.setShortcut(QKeySequence('Space'))
		self.play_action.triggered.connect(self.toggle_play)
		self.addAction(self.play_action)
		(self.library_area if self.is_android else QApplication.instance()).installEventFilter(self)
		self.setStatusBar(FadingStatusBar(self))
		self.folder_probe = FolderProbe(self)
		self.folder_probe.answered.connect(self.library_reachable)
		self.library_waiting = None  # (root, selected) while a saved music folder is being reached
		self.library_retry_delay = LIBRARY_RETRY_FIRST
		self.library_retry = QTimer(self)
		self.library_retry.setSingleShot(True)
		self.library_retry.timeout.connect(lambda: self.library_waiting and self.open_library_when_reachable(*self.library_waiting))
		self.saved_library_timer = QTimer(self)
		self.saved_library_timer.setSingleShot(True)
		self.saved_library_timer.timeout.connect(self.open_saved_library)
		if not self.first_run_needed:
			self.saved_library_timer.start(0)
		geometry = self.settings.value('window_geometry')
		if geometry is not None:
			self.restoreGeometry(geometry)
		QTimer.singleShot(0, self.restore_last_session)
		self.taskbar = WindowsTaskbar(self, transport_icon)
		if self.is_android:
			self.enter_live_theme()
			QApplication.instance().focusWindowChanged.connect(self.refresh_live_theme)
			self.settings_prepare_timer.start()
		self.update_responsive_layout(animate=False)
		self.disc_timer = QTimer(self)
		self.disc_timer.setInterval(3000)
		self.disc_timer.timeout.connect(self.poll_optical_discs)
		if sys.platform == 'win32' and QApplication.platformName() == 'windows':
			from windows_identity import update_windows_identity
			update_windows_identity(QApplication.instance())
			self.disc_timer.start()
			QTimer.singleShot(0, self.poll_optical_discs)

	def set_theme(self, name, colors=None, artwork_active=None):
		self.clear_theme_fade()
		self.leave_live_theme()
		if name not in THEMES:
			name = 'chunky'
		saved = self.saved_theme_colors()
		accent = saved['themeAccent']
		QApplication.instance().setProperty('playerTheme', name)
		for prop, color in saved.items():
			QApplication.instance().setProperty(prop, color)
		QApplication.instance().setProperty('artworkTheme', bool(colors) if artwork_active is None else artwork_active)
		QApplication.instance().setProperty('customColorTheme', self.settings.value('selected_color_theme', '') not in ('', *DEFAULT_THEME_IDS))
		if colors:
			colors = dict(colors)
			if colors.get('themeBackground') and (artwork_active or (artwork_active is None and 'brandLineColor' not in colors)):
				colors['brandLineColor'] = QColor(colors['themeBackground']).name()
			for prop, color in colors.items():
				QApplication.instance().setProperty(prop, color)
			accent = colors['themeAccent']
		app = QApplication.instance()
		install_live_scrollbars(app)
		if not self.is_android:
			install_raised_tooltips(app)
		marker = QColor(str(self.settings.value('marker_text_color', MARKER_COLOR_DEFAULT)))
		app.setProperty('handwritingColor', marker.name() if marker.isValid() else MARKER_COLOR_DEFAULT)
		app.setProperty('audioOutputDevice', str(self.settings.value('audio_output_device', '')))
		properties = {key: prop for _, _, key, prop, _ in COLOR_SETTINGS}
		for alias, canonical in MERGED_COLOR_SETTINGS.items():
			app.setProperty(properties[alias], app.property(properties[canonical]))
		migrate_button_size(self.settings)
		rounding = max(0, min(100, int(self.settings.value('corner_roundness', NUMERIC_DEFAULTS['corner_roundness']))))
		QApplication.instance().setProperty('cornerRoundness', rounding)
		resolved_fonts = font_sizes(self.settings)
		for key, default in NUMERIC_DEFAULTS.items():
			if key.endswith('_font_size') or key in ('button_size', 'button_icon_size', 'ui_thickness', 'folder_vertical_spacing', 'button_sound_volume', 'case_open_volume', 'case_close_volume'):
				prop = key.split('_')[0] + ''.join(word.title() for word in key.split('_')[1:])
				source = MERGED_NUMERIC_SETTINGS.get(key, key)
				value = resolved_fonts[key] if key.endswith('_font_size') else signed_setting_int(self.settings.value(source, default))
				QApplication.instance().setProperty(prop, value)
		prepare_button_sounds()
		prepare_case_sounds()
		QApplication.instance().setProperty('trackListVerticalSpacing', max(-32, min(48,
			signed_setting_int(self.settings.value('track_list_vertical_spacing', NUMERIC_DEFAULTS['track_list_vertical_spacing'])))))
		fonts = QApplication.instance().property('availableFonts') or []
		ui_font_id = str(self.settings.value('ui_font', UI_FONT_DEFAULT))
		ui_font = resolve_font(fonts, ui_font_id)
		family = ui_font_id.removeprefix('system:') if ui_font_id.startswith('system:') else (ui_font['family'] if ui_font else '')
		if family not in QFontDatabase.families():
			fallback = resolve_font(fonts, UI_FONT_DEFAULT)
			family = fallback['family'] if fallback else QApplication.instance().font().family()
		app.setProperty('uiFontFamily', family)
		interface_font = QFontDatabase.font(family, 'Bold' if ui_font_id.split('::')[0] == UI_FONT_DEFAULT else '', 10)
		interface_font.setFamilies(font_families(family))
		configure_font_rendering(interface_font)
		if app.font() != interface_font:
			app.setFont(interface_font)
		app.setProperty('trackListFamily', family)
		self.refresh_theme_colors(update_tracklist=True)
		self.settings.setValue('theme', name)
		if hasattr(self, 'brand'):
			self.brand.updateGeometry()
			self.brand.update()
		if hasattr(self, 'grid'):
			self.album_size.setValue(int(self.settings.value('album_scale', NUMERIC_DEFAULTS['album_scale'])))
			self.grid.set_cleaning(self.settings.value('i_like_cleaning', CLEANING_DEFAULT, type=bool))
			self.tidy_button.setVisible(self.grid.cleaning_enabled)
			self.grid.set_hover_options(float(self.settings.value('hover_rotation', NUMERIC_DEFAULTS['hover_rotation'])),
										float(self.settings.value('hover_growth', NUMERIC_DEFAULTS['hover_growth'])),
										int(self.settings.value('album_horizontal_spacing', NUMERIC_DEFAULTS['album_horizontal_spacing'])),
										int(self.settings.value('album_vertical_spacing', NUMERIC_DEFAULTS['album_vertical_spacing'])),
										int(self.settings.value('hover_lift', NUMERIC_DEFAULTS['hover_lift'])))
		if hasattr(self, 'play'):
			self.album_scale_icon.update()
			self.album_presentation.update_theme()
			self.seek.knob = accent_knob(accent, QApplication.instance().property('buttonFill'))
			self.update_transport_icons()
			self.seek.update()
			artwork_signature = (app.property('handwritingColor'), resolved_fonts['handwriting_font_size'])
			if artwork_signature == getattr(self, '_artwork_settings_signature', None):
				self.grid.viewport().update()
				return
			self._artwork_settings_signature = artwork_signature
			self.clear_case_cache()
			self.grid.viewport().update()
			if self.viewed_album is not None:
				album = self.viewed_album
				self.album_artwork.pixmap = cd_case_pixmap(album.artwork, album.title,
					handwriting_font=self.artist_handwriting(album.folder.parent), case_key=str(album.folder))
				self.album_artwork.update()
			if self.queue_index >= 0:
				album = self.queue[self.queue_index][1]
				self.update_now_playing_cover(album)
			else:
				self.update_now_playing_cover()

	def refresh_theme_colors(self, update_tracklist=False):
		"""Update colors without resetting layouts, artwork or UI animations."""
		app = QApplication.instance()
		app.setProperty('brandTextColor', app.property('themeHighlight'))
		for prop in ('buttonTextColor', 'buttonIconColor', 'disabledTextColor'):
			app.setProperty(prop, app.property('themeBackgroundAccent'))
		for prop in ('secondaryTextColor', 'headingTextColor', 'selectedTextColor',
					'timelineTextColor', 'paperTextColor'):
			app.setProperty(prop, app.property('textColor'))
		self.title_bars.set_colors(app.property('themeBackground'), app.property('textColor'))
		window_frames().refresh()
		if (update_tracklist and getattr(self, 'album_presentation', None) is not None
				and self.album_presentation.uses_global_text):
			self.album_presentation.update_theme()
		colors = {prop: app.property(prop) for _, _, _, prop, _ in COLOR_SETTINGS}
		accent, background, timeline = (colors[prop] for prop in ('themeAccent', 'themeBackground', 'timelineColor'))
		rounding = app.property('cornerRoundness')
		transition = getattr(self, 'theme_renderer', None)
		if transition is not None:
			transition.update_colors()
			self.brand.update()
			self.seek.knob = accent_knob(accent, app.property('buttonFill'))
			self.seek.update()
			self.update_transport_icons()
			return
		style = chunky_style(BASE_STYLE, accent, background, timeline, rounding)
		style += text_style()
		style += 'QListWidget#albumGrid::item:hover, QListWidget#albumGrid::item:selected { background: transparent; border: none; }'
		style += '''
QTreeView, QTableWidget, QTabWidget::pane { border-radius: 8px; }
QTabBar::tab, QMenu, QSpinBox, QDoubleSpinBox { border-radius: 6px; }
QToolTip { border-radius: 4px; }
'''
		style = round_stylesheet(style, rounding)
		# Cap radii to the available width so extra rounding never becomes square.
		panel = QColor(background).name()
		style += f'''
QTreeView#fileBrowser QScrollBar:vertical {{ background: {panel}; border-radius: {12 * rounding / 100:g}px; }}
QTreeView#fileBrowser QScrollBar:horizontal {{ background: {panel}; border-radius: {12 * rounding / 100:g}px; }}
QTreeView#fileBrowser QScrollBar::sub-page, QTreeView#fileBrowser QScrollBar::add-page {{ border-radius: {4 * rounding / 100:g}px; }}
QWidget#fileBrowserScrollBarContainer, QTreeView#fileBrowser::corner {{ background: transparent; }}
QTreeView#fileBrowser::item:selected, QTreeView#fileBrowser::item:hover {{ background: transparent; }}
QTreeView#fileBrowser::branch {{ background: transparent; }}
QTreeView#fileBrowser {{ outline: none; background: transparent; }}
'''
		if self.is_android:
			style = strip_theme_colors(style)
		if QApplication.instance().styleSheet() != style:
			QApplication.instance().setStyleSheet(style)
		if hasattr(self, 'disc_panel') and self.optical_discs:
			target = min(3, self.disc_list.count()) * self.disc_list.sizeHintForRow(0) + 10
			if target != self.disc_panel.content_height:
				self.disc_panel.reveal(target)
		if hasattr(self, 'play'):
			self.update_button_sizes()
		if hasattr(self, 'brand'):
			self.brand.update()
		if hasattr(self, 'play'):
			self.album_scale_icon.update()
			self.seek.knob = accent_knob(accent, app.property('buttonFill'))
			self.update_transport_icons()
			self.seek.update()
		self.update()
		if self.live_theme:
			self.enter_live_theme()

	def theme_fade_seconds(self):
		seconds = self.settings.value('theme_fade_seconds', NUMERIC_DEFAULTS['theme_fade_seconds'], type=float)
		return max(0, min(THEME_FADE_MAX_SECONDS, seconds))

	def clear_theme_fade(self):
		fading = getattr(self, 'theme_fade', None) is not None
		if fading:
			self.theme_fade.stop()
			self.theme_fade.deleteLater()
			self.theme_fade = None
		if getattr(self, 'theme_renderer', None) is not None and (fading or not self.live_theme):
			if not self.live_theme:
				self.leave_live_theme()
			self.seek.fade_colors = None
			self.freeze_case_theme(None)
			self.refresh_theme_colors()
			self.grid.viewport().update()
			self.cover.update()

	def leave_live_theme(self):
		if getattr(self, 'theme_renderer', None) is not None:
			self.theme_renderer.finish()
			self.theme_renderer = None

	def enter_live_theme(self):
		"""Android stays on palette colors so a new album never reloads the whole stylesheet."""
		self.live_theme = True
		self.theme_renderer = ThemeTransition(self)
		self.theme_renderer.update_colors()

	def refresh_live_theme(self, *_):
		if self.live_theme and self.theme_renderer is not None:
			self.theme_renderer.update_colors()

	def freeze_case_theme(self, theme):
		"""Keep cached cases through a fade; rebuilding them for every color step is what makes it slow."""
		self.grid.frozen_theme = theme
		self.cover.frozen_theme = theme

	def now_playing_theme_colors(self):
		if not self.settings.value('artwork_theme_enabled', ARTWORK_THEME_DEFAULT, type=bool):
			return None
		if 0 <= self.queue_index < len(self.queue):
			colors = self.cached_theme_colors(self.queue[self.queue_index][1].artwork,
											str(self.settings.value('artwork_theme_mode', ARTWORK_THEME_MODE_DEFAULT)))
			if colors is not None:
				colors.pop('paperBackgroundColor', None)  # Belongs to the track list, not the app.
			return colors
		return None

	def album_track_theme_colors(self, artwork):
		return self.cached_theme_colors(
			artwork, str(self.settings.value('artwork_theme_mode', ARTWORK_THEME_MODE_DEFAULT)))

	def album_paper_colors(self, artwork):
		"""Album colors for the track list; albums without art use the default theme."""
		colors = self.album_track_theme_colors(artwork)
		if colors is None:
			colors = self.saved_theme_colors()
			colors['paperBackgroundColor'] = colors['themeBackground']
		return colors

	def refresh_open_album_colors(self):
		if self.viewed_album is not None:
			self.album_presentation.set_artwork(self.viewed_album.artwork, self.album_paper_colors(self.viewed_album.artwork),
												fade_ms=round(self.theme_fade_seconds() * 1000))

	def store_theme_colors(self, job, colors):
		self.theme_colors[job] = colors
		self.theme_colors.move_to_end(job)
		while len(self.theme_colors) > THEME_COLOR_CACHE_SIZE:
			self.theme_colors.popitem(last=False)

	def cached_theme_colors(self, artwork, mode):
		job = artwork, mode
		if job in self.theme_colors:
			self.theme_colors.move_to_end(job)
		else:
			self.store_theme_colors(job, artwork_theme_colors(artwork, mode))
		colors = self.theme_colors[job]
		return dict(colors) if colors is not None else None

	def prepare_visible_themes(self):
		if self.closing or self.theme_preparer is not None or not self.grid.isVisible():
			return
		columns = self.grid.layout_columns
		pitch = max(1, self.grid.row_pitch())
		first = self.grid.verticalScrollBar().value() // pitch * columns
		visible = (self.grid.viewport().height() // pitch + 2) * columns
		mode = str(self.settings.value('artwork_theme_mode', ARTWORK_THEME_MODE_DEFAULT))
		jobs = []
		for row in range(first, min(self.grid.count(), first + visible)):
			job = self.albums[self.grid.item(row).data(Qt.UserRole)].artwork, mode
			if job[0] and job not in self.theme_colors and job not in jobs:
				jobs.append(job)
		if jobs:
			self.theme_preparer = ThemePreparer(jobs, self)
			self.theme_preparer.ready.connect(self.store_theme_colors)
			self.theme_preparer.finished.connect(self.theme_preparer_finished)
			self.theme_preparer.start(QThread.LowPriority)

	def theme_preparer_finished(self):
		self.theme_preparer.deleteLater()
		self.theme_preparer = None
		if QScroller.scroller(self.grid.viewport()).state() == QScroller.Inactive:
			self.theme_prepare_timer.start()

	def grid_scroll_state_changed(self, state):
		self.theme_prepare_timer.stop()
		if state != QScroller.Inactive:
			if self.theme_preparer is not None:
				self.theme_preparer.requestInterruption()
		else:
			self.theme_prepare_timer.start()

	def saved_theme_colors(self):
		colors = {}
		selected = next((preset for preset in saved_color_themes(self.settings)
						if preset['id'] == self.settings.value('selected_color_theme', '')), None)
		base = selected['colors'] if selected is not None else custom_color_settings(self.settings)
		for _, _, key, prop, default in COLOR_SETTINGS:
			canonical = MERGED_COLOR_SETTINGS.get(key, key)
			color = QColor(base[canonical])
			colors[prop] = color.name() if color.isValid() else default
		return simplify_theme_colors(colors)

	def theme_from_now_playing(self):
		app = QApplication.instance()
		custom = self.settings.value('selected_color_theme', '') not in ('', *DEFAULT_THEME_IDS)
		mode_changed = app.property('customColorTheme') != custom
		app.setProperty('customColorTheme', custom)
		artwork_colors = self.now_playing_theme_colors()
		target = self.saved_theme_colors()
		target.update(artwork_colors or {})
		for prop in ('brandTextColor',):
			target[prop] = target['themeHighlight']
		# An unchanged album must not restart a transition already in progress.
		if getattr(self, 'theme_target', None) == target and getattr(self, 'theme_fade', None) is not None:
			return
		app = QApplication.instance()
		if all(app.property(prop) == color for prop, color in target.items()):
			# A new target can equal the current frame while an older fade is
			# still running; cancel that fade so it cannot restore stale colors.
			self.clear_theme_fade()
			self.theme_target = target
			if mode_changed or bool(app.property('artworkTheme')) != bool(artwork_colors):
				app.setProperty('artworkTheme', bool(artwork_colors))
				self.refresh_theme_colors()
			return
		start = {prop: QColor(app.property(prop)) for prop in target}
		timeline_start = self.seek.colors()
		self.clear_theme_fade()
		self.theme_target = target
		target_colors = {prop: QColor(color) for prop, color in target.items()}
		duration = self.theme_fade_seconds()
		if duration == 0:
			for prop, color in target.items():
				app.setProperty(prop, color)
			app.setProperty('artworkTheme', bool(artwork_colors))
			self.refresh_theme_colors()
			return
		# Keep the dynamic surfaces active until the final fallback frame.
		app.setProperty('artworkTheme', True)
		timeline_target = timeline_colors(target['themeBackground'], target['themeAccent'],
										target['themeBackgroundAccent'])
		self.seek.fade_colors = timeline_start
		self.freeze_case_theme((app.property('themeBackground'), case_frame_color().name()))
		if self.theme_renderer is None:
			self.theme_renderer = ThemeTransition(self)
		self.theme_renderer.update_colors()
		self.theme_fade = QVariantAnimation(self)
		self.theme_fade.setDuration(round(duration * 1000))
		self.theme_fade.setStartValue(0.0)
		self.theme_fade.setEndValue(1.0)
		self.theme_fade.setEasingCurve(QEasingCurve.Linear)
		last_frame = -100
		step_interval = ANDROID_THEME_STEP_MS if self.is_android else 16

		def advance(amount):
			nonlocal last_frame
			elapsed = self.theme_fade.currentTime()
			if amount < 1 and elapsed - last_frame < step_interval:
				return
			last_frame = elapsed
			self.seek.fade_colors = tuple(
				QColor(*(round(a + (b - a) * amount) for a, b in
						zip(first.getRgb()[:3], second.getRgb()[:3])))
				for first, second in zip(timeline_start, timeline_target))
			for prop, first in start.items():
				second = target_colors[prop]
				color = QColor(*(round(a + (b - a) * amount) for a, b in
								zip(first.getRgb()[:3], second.getRgb()[:3])))
				app.setProperty(prop, color.name())
			app.setProperty('brandLineColor', QColor(app.property('themeBackground')).name())
			if amount >= 1:
				app.setProperty('artworkTheme', bool(artwork_colors))
			self.refresh_theme_colors()

		self.theme_fade.valueChanged.connect(advance)
		self.theme_fade.finished.connect(self.clear_theme_fade)
		self.theme_fade.start()

	def update_now_playing_cover(self, album=None, instant=False):
		album_changed = self.return_previous_playing_album(album)
		self.sync_now_playing_cover()
		self.cover.sheen_key = str(album.folder) if album is not None else ''
		self.cover.setCursor(Qt.PointingHandCursor if album is not None else Qt.ArrowCursor)
		if album is None:
			self.now_playing.reveal(False)
			return
		font = self.artist_handwriting(album.folder.parent)
		case = cd_case_pixmap(album.artwork, album.title, handwriting_font=font,
							case_key=str(album.folder))
		self.cover.setPixmap(case)
		self.now_playing.reveal(True, animate=not instant)
		if hasattr(self, 'track_title'):
			self.track_title.span_changed()
		if self.now_playing.resizable and self.now_playing.height() == 0:
			height = self.browser_splitter.contentsRect().height()
			self.browser_splitter.setSizes([round(height * .4), round(height * .6)])
		if album_changed and not instant:
			self.bring_playing_album_in(album)

	def show_first_run_setup(self):
		self.recap_timer.start()
		if not self.first_run_needed:
			self.show_pending_recap()
			return
		self.settings.setValue('welcome_started', True)
		self.settings.sync()
		dialog = FirstRunDialog(self.settings, self)
		accepted = dialog.exec() == QDialog.Accepted
		self.first_run_needed = False
		if accepted:
			self.apply_settings()
		if self.current_folder is None:
			self.open_saved_library()

	def show_pending_recap(self):
		if getattr(self, 'recap_dialog', None) is not None:
			return
		summary = pending_recap(self.settings)
		if summary is not None:
			self.settings.setValue(RECAP_SHOWN_KEY, summary.year)
			self.show_recap(summary)

	def show_recap(self, summary):
		self.recap_dialog = RecapDialog(summary, self, self)
		self.recap_dialog.destroyed.connect(lambda: setattr(self, 'recap_dialog', None))
		self.recap_dialog.show()

	def recap_artwork(self, entry):
		folder = Path(entry.folder)
		if not filesystem_path(folder).is_dir():
			return b''
		return folder_art(folder) or (read_track(Path(entry.path))[1] if entry.path else b'')

	def recap_case(self, entry, artwork):
		folder = Path(entry.folder)
		return cd_case_pixmap(artwork, folder.name, handwriting_font=self.artist_handwriting(folder.parent),
							case_key=str(folder))

	def open_saved_library(self):
		# library_opened is set by select_folder once the folder really opens. Until then the tree can pick
		# entries by itself, and those must not be scanned or saved over the music folder still being reached.
		self.open_library_when_reachable(*self.saved_library())

	def saved_library(self):
		last = Path(str(self.settings.value('folder', music_directory())))
		return Path(str(self.settings.value('browser_root', last))), last

	def library_state(self):
		if self.library_waiting is not None:
			return *self.library_waiting, True
		if self.saved_library_timer.isActive():
			return *self.saved_library(), True
		return self.files.filePath(self.tree.rootIndex()), self.current_folder, False

	def open_library_when_reachable(self, root, selected=None):
		"""Open a saved music folder once it answers. A network share may be asleep or offline,
		so the check runs in the background and keeps retrying until it can be reached."""
		root = Path(root)
		selected = Path(selected) if selected is not None else root
		if self.library_waiting != (root, selected):
			self.library_retry_delay = LIBRARY_RETRY_FIRST
		self.library_waiting = root, selected
		self.library_retry.stop()
		if self.current_folder is None:
			self.count_label.setText('Opening music folder…')
		self.folder_probe.check([root, selected] if selected != root else [root])

	def library_reachable(self, request, found):
		if request != self.folder_probe.request or self.closing or self.library_waiting is None:
			return
		root, selected = self.library_waiting
		if found is None:
			if self.current_folder is None:
				self.count_label.setText('Music folder not reachable')
			self.statusBar().showMessage(f"Can't reach {root}. Trying again…", 0)
			self.library_retry.start(self.library_retry_delay)
			self.library_retry_delay = min(LIBRARY_RETRY_LONGEST, self.library_retry_delay * 2)
			return
		retried = self.library_retry_delay != LIBRARY_RETRY_FIRST
		self.select_folder(root, selected) if Path(found) == root else self.select_folder(found)
		# The scan's finish shows the note, so its own tidy-up of the status bar doesn't wipe it.
		self.library_reconnected = retried

	def edit_theme_settings(self):
		if getattr(self, 'settings_dialog', None) is not None:
			self.settings_dialog.raise_()
			self.settings_dialog.activateWindow()
			return
		self._applied_settings = {key: self.settings.value(key) for key in self.settings.allKeys()}
		dialog = self.take_prepared_settings() or ThemeSettingsDialog(self.settings, self)
		self.settings_dialog = dialog
		dialog.applied.connect(self.apply_settings)
		def finished(result):
			self.settings_dialog = None
			dialog.deleteLater()
			if result == QDialog.Accepted and getattr(dialog, 'restart_requested', False):
				QTimer.singleShot(0, self.request_restart)
			elif self.is_android:
				self.settings_prepare_timer.start()
		dialog.finished.connect(finished)
		dialog.show()
		self.refresh_live_theme()

	def request_restart(self):
		"""Close normally, saving the session; the app starts again once this run has ended."""
		QApplication.instance().setProperty('restartRequested', True)
		self.close()

	def settings_values(self):
		return {key: self.settings.value(key) for key in self.settings.allKeys()
				if key not in VOLATILE_SETTINGS and not key.startswith('session/')}

	def prepare_settings(self):
		"""Build Settings while idle, because phones take most of a second to do it on demand."""
		if (self.closing or self.prepared_settings is not None or getattr(self, 'settings_dialog', None) is not None
				or self.first_run_needed or QApplication.activeModalWidget() is not None):
			return
		if self.settings_build is None:
			if self.user_is_interacting():
				self.settings_prepare_timer.start()
				return
			self.settings_build = ThemeSettingsDialog(self.settings, self, staged=True)
			self.settings_build_values = self.settings_values()
		self.continue_settings_build()

	def user_is_interacting(self):
		return (QApplication.mouseButtons() != Qt.NoButton
				or QScroller.scroller(self.grid.viewport()).state() != QScroller.Inactive)

	def continue_settings_build(self):
		"""Build a few steps per event-loop turn; pause while a finger is down or a list is moving."""
		dialog = self.settings_build
		if dialog is None or self.closing:
			return
		if self.user_is_interacting():
			self.settings_build_timer.start(120)
			return
		began = time.perf_counter()
		while time.perf_counter() - began < SETTINGS_BUILD_SLICE_SECONDS:
			try:
				done = dialog.advance_build()
			except Exception:
				self.discard_prepared_settings()  # Settings will be built on demand instead.
				raise
			if done:
				self.settings_build = None
				dialog.color_preview_timer.stop()
				dialog.ensurePolished()
				self.prepared_settings = dialog
				self.prepared_settings_values = self.settings_build_values
				return
		self.settings_build_timer.start(0)

	def discard_prepared_settings(self):
		if self.prepared_settings is not None:
			self.prepared_settings.deleteLater()
			self.prepared_settings = None
		if self.settings_build is not None:
			self.settings_build_timer.stop()
			self.settings_build.deleteLater()
			self.settings_build = None

	def take_prepared_settings(self):
		dialog = self.prepared_settings
		if dialog is None or self.prepared_settings_values != self.settings_values():
			self.discard_prepared_settings()
			return None
		self.prepared_settings = None
		dialog.original_settings = {key: self.settings.value(key) for key in self.settings.allKeys()}
		dialog.original_library_state = self.library_state()
		return dialog

	def apply_settings(self):
		app = QApplication.instance()
		values = {key: self.settings.value(key) for key in self.settings.allKeys()}
		previous = getattr(self, '_applied_settings', {})
		changed = {key for key in values.keys() | previous.keys() if values.get(key) != previous.get(key)}
		self._applied_settings = values
		geometry_keys = set(FONT_SCALE_KEYS.values()) | {
			'theme', 'main_font_size', 'ui_font', 'button_size', 'button_icon_size', 'ui_thickness',
			'corner_roundness', 'folder_vertical_spacing', 'track_list_vertical_spacing', 'marker_text_color'}
		geometry_changed = not previous or bool(changed & geometry_keys)
		if geometry_changed:
			current = {prop: app.property(prop) for _, _, _, prop, _ in COLOR_SETTINGS}
			self.set_theme(str(self.settings.value('theme', THEME_DEFAULT)), current,
						bool(app.property('artworkTheme')))
		else:
			if 'album_scale' in changed:
				self.album_size.setValue(self.settings.value('album_scale', NUMERIC_DEFAULTS['album_scale'], type=int))
			for key in ('button_sound_volume', 'case_open_volume', 'case_close_volume'):
				if key in changed:
					prop = key.split('_')[0] + ''.join(word.title() for word in key.split('_')[1:])
					app.setProperty(prop, self.settings.value(key, NUMERIC_DEFAULTS[key], type=int))
			if 'i_like_cleaning' in changed:
				self.grid.set_cleaning(self.settings.value('i_like_cleaning', CLEANING_DEFAULT, type=bool))
				self.tidy_button.setVisible(self.grid.cleaning_enabled)
			if changed & {'hover_rotation', 'hover_growth', 'hover_lift', 'album_horizontal_spacing', 'album_vertical_spacing'}:
				self.grid.set_hover_options(*(self.settings.value(key, NUMERIC_DEFAULTS[key], type=kind)
					for key, kind in (('hover_rotation', float), ('hover_growth', float),
									('album_horizontal_spacing', int), ('album_vertical_spacing', int), ('hover_lift', int))))
		color_keys = {key for _, _, key, _, _ in COLOR_SETTINGS} | {
			'artwork_theme_enabled', 'artwork_theme_mode', 'selected_color_theme', 'custom_theme_colors'}
		if geometry_changed or changed & color_keys:
			self.theme_from_now_playing()
			self.refresh_open_album_colors()
		if not previous or 'continuous_playback' in changed:
			self.set_controls()
		if not previous or 'case_speed' in changed:
			app.setProperty('caseSpeed', self.settings.value('case_speed', NUMERIC_DEFAULTS['case_speed'], type=int))
		if not previous or 'audio_output_device' in changed:
			app.setProperty('audioOutputDevice', str(self.settings.value('audio_output_device', '')))
			self.refresh_audio_output()
		dialog = getattr(self, 'settings_dialog', None)
		if dialog is not None and dialog.restoring and dialog.original_library_state is not None:
			root, selected, waiting = dialog.original_library_state
			if waiting:
				if self.library_waiting != (root, selected):
					self.open_library_when_reachable(root, selected)
			elif selected is not None:
				if self.current_folder != selected or self.files.filePath(self.tree.rootIndex()) != root:
					self.select_folder(Path(root), selected)
			else:
				self.generation += 1
				for scanner in self.scanners:
					if isinstance(scanner, Scanner):
						scanner.requestInterruption()
				self.current_folder = None
				self.files.setRootPath(root)
				self.tree.setRootIndex(self.files.index(root))
				self.grid.clear()
				self.albums = []
				self.clear_case_cache()
				self.count_label.setText('No folder selected')
			return
		if self.first_run_needed:
			return
		folder = Path(str(self.settings.value('browser_root', self.current_folder or Path.home() / 'Music')))
		current_root = self.files.filePath(self.tree.rootIndex())
		waiting_for = self.library_waiting[0] if self.library_waiting else None
		if str(folder) != str(Path(current_root)) and folder != waiting_for:
			self.open_library_when_reachable(folder, Path(str(self.settings.value('folder', folder))))

	def update_transport_icons(self):
		playing = self.player.playbackState() == QMediaPlayer.PlayingState
		for button, name, label in (
			(self.play, 'pause' if playing else 'play', 'Pause' if playing else 'Play'),
			(self.previous, 'previous', 'Previous'),
			(self.next, 'next', 'Next'),
			(self.album_button, 'album', 'Open playing album'),
			(self.settings_button, 'settings', 'Settings'),
		):
			button.setText('')
			app = QApplication.instance()
			color = (app.property('themeAccent') if button.property('themeRole') == 'highlight'
					else app.property('themeBackgroundAccent')) or '#cfe10e'
			disabled = color
			button.setIcon(transport_icon(name, color, disabled))
			size = round(QApplication.instance().property('buttonIconSize') or 20)
			button.setIconSize(QSize(size, size))
			button.setAccessibleName(label)
			button.setToolTip('' if button in (self.play, self.previous, self.next, self.album_button) else label)
		self.place_settings_button()

	def theme_name_suggestion(self):
		album = self.queue[self.queue_index][1] if 0 <= self.queue_index < len(self.queue) else self.viewed_album
		if album is None and self.grid.currentItem() is not None:
			album = self.albums[self.grid.currentItem().data(Qt.UserRole)]
		return album.title if album is not None else 'Custom colors'

	def resizeEvent(self, event):
		super().resizeEvent(event)
		if hasattr(self, 'album_presentation'):
			self.album_presentation.arrange()
		if hasattr(self, 'back_action'):
			self.update_responsive_layout()

	def restore_sidebar_split(self):
		height = self.now_playing.height()
		available = self.browser_splitter.contentsRect().height() - self.browser_splitter.handleWidth()
		self.browser_splitter.setSizes([max(0, available - height), height])

	@Slot()
	def fit_title_area(self):
		# A Qt slot rather than a plain method, so the frame's connection back to the window never keeps it alive.
		self.arrange_title_area()

	def arrange_title_area(self):
		"""Beside the sidebar, the logo rises next to the title bar and only the album side stays below it."""
		framed = self.window_frame is not None
		beside_logo = framed and not self.compact_mode
		side = WINDOW_MARGIN - FRAME_BAND if framed else WINDOW_MARGIN
		top = 0 if beside_logo else TITLE_CONTENT_OVERLAP if framed else WINDOW_MARGIN
		bottom = TRANSPORT_FRAME_GAP if framed else self.outer_layout.contentsMargins().bottom()
		# The sidebar keeps its place against the frame in both layouts; only the albums need the side room.
		left = 0 if framed else side
		self.outer_layout.setContentsMargins(left, top, side, bottom)
		# The albums reach up to the frame, so they show above the header panel floating over them.
		below_title = self.window_frame.title_bar_height() - FRAME_BAND - top if beside_logo else 0
		self.header_top_gap = side if beside_logo else 0
		library_gap = side - PANE_GAP if framed else LIBRARY_GAP
		compact_gap = side if framed else 0
		self.library_layout.setContentsMargins(compact_gap if self.compact_mode else library_gap, below_title, 0, 0)
		if framed:
			# Below the title bar the logo is as far under the window buttons as it is under the frame's top beside them.
			self.sidebar_layout.setContentsMargins(0, 0 if beside_logo else FRAME_BAND - TITLE_PANEL_PADDING, 0, side)
		if self.window_frame is not None:
			self.window_frame.merge_widget(self.brand if beside_logo else None)
			self.window_frame.merge_side(self.browser_splitter)
			# The logo is drawn flat on the frame in every layout, only beside the title bar does it move the window.
			self.brand.setProperty('onWindowFrame', True)
			self.brand.updateGeometry()
			self.brand.update()
			self.window_frame.title_bar.title.setVisible(False)
		self.fit_browser_to_logo()
		self.place_settings_button()
		self.place_album_scroll_bar()
		self.place_album_header()
		self.align_header_to_window_buttons()

	def fit_browser_to_logo(self):
		"""On the frame, the folder list starts as far below the lettering as the lettering is below the top."""
		if self.window_frame is None:
			return
		brand = self.brand
		lettering_top, lettering_bottom, shadow_bottom = brand.lettering_span()
		brand_top = brand.mapTo(self, QPoint()).y()
		top_edge = 0 if not self.compact_mode else self.window_frame.title_bar_height() - TITLE_PANEL_PADDING
		gap = brand_top + lettering_top - top_edge
		brand_height = ceil(shadow_bottom)
		brand.frame_gap = brand_height - ceil(brand.background_rect().height())
		brand.updateGeometry()
		tree = self.tree
		tree_offset = tree.mapTo(self, QPoint()).y() - (brand_top + brand.height())
		padding = round(lettering_bottom + gap - brand_height - tree_offset)
		# The search button's face rises out of the list by the thickness, and needs that much room above it.
		tree.set_top_padding(max(ceil(ui_depth()), padding))

	def update_responsive_layout(self, animate=True):
		frame = self.frameGeometry()
		compact = frame.width() < NARROW_WINDOW_WIDTH
		if compact != self.compact_mode:
			self.compact_mode = compact
			self.now_playing.set_resizable(compact or self.is_android)
			self.arrange_title_area()
			self.place_album_header()
			if compact and self.viewed_album is not None:
				self.workspace.set_page('library', animate=False)
			if compact:
				height = self.browser_splitter.contentsRect().height()
				self.browser_splitter.setSizes([round(height * .4), round(height * .6)])
		# Phones in landscape need the logo's height for the file browser.
		self.brand.setVisible(not (self.is_android and not compact))
		self.workspace.set_compact(compact, animate)
		self.transport.set_mix(self.workspace.mode_mix)
		self.update_compact_navigation()

	def place_album_scale_icon(self):
		if self.window_frame is None:
			return
		bar = self.window_frame.title_bar
		icon = self.album_scale_icon
		if bar.wrapped:
			if icon.parentWidget() is not bar:
				icon.setParent(bar)
				self.album_header.set_aside = [icon]
			button = next(iter(bar.buttons.values()))
			face_middle = button.y() + button.face_rect()[0].center().y()
			slider_left = self.album_size.mapTo(bar, QPoint()).x() + CONTROL_HEADROOM
			icon.move(slider_left, round(face_middle - icon.height() / 2))
			icon.setVisible(self.album_header.isVisible())
		elif icon.parentWidget() is bar:
			self.album_header.set_aside = []
			self.album_scale_layout.insertWidget(0, icon)
			icon.show()

	def align_header_to_window_buttons(self):
		if self.window_frame is None or self.album_header.parentWidget() is not self.window_frame.title_bar:
			return
		face = control_face(button_paint_rect(self.sort_albums), widget=self.sort_albums)
		self.window_frame.align_title_content(self.sort_albums.mapTo(self.album_header, face.topLeft().toPoint()).y())

	def place_settings_button(self):
		if self.is_android or not hasattr(self, 'settings_button'):
			return
		search = self.tree.search_bar
		button = self.settings_button
		# Under the title bar the sidebar can't reach the frame's corner, so the button sits on the window there.
		on_title_bar = self.compact_mode and self.window_frame is not None
		home = self if on_title_bar else self.settings_home
		if button.parentWidget() is not home:
			button.setParent(home)
		button.setVisible(not on_title_bar or self.workspace.page == 'browser')
		button.setFixedSize(search.collapsed_width(), search.preferred_height())
		icon = search_icon_size(search.face_height())
		button.setIconSize(QSize(icon, icon))
		# In line with the search button below it, and centered on the logo beside it.
		face_center = (BUTTON_SHADOW + CONTROL_HEADROOM + button_paint_rect(button).bottom()) / 2
		if self.compact_mode and self.window_frame is not None:
			# In the frame's top left corner, where it sits beside the logo in the wide layout.
			logo_center = button.parentWidget().mapFrom(self, QPoint(0, round(FRAME_BAND + self.brand.background_rect().center().y()))).y()
		else:
			logo_center = self.brand.mapTo(button.parentWidget(), self.brand.background_rect().center().toPoint()).y()
		button.move(button.parentWidget().mapFrom(self, search.mapTo(self, QPoint())).x(), round(logo_center - face_center))
		button.raise_()
		self.center_logo_on_browser()

	def center_logo_on_browser(self):
		brand = self.brand
		list_area = self.tree.viewport()
		center = brand.mapFrom(self, list_area.mapTo(self, QPoint(list_area.width() // 2, 0))).x()
		button = self.settings_button
		if button.isVisible():
			button_right = brand.mapFrom(self, button.mapTo(self, QPoint(button_paint_rect(button).right(), 0))).x()
			center = max(center, ceil(button_right + brand.lettering_bounds().width() / 2))
		if brand.lettering_center != center:
			brand.lettering_center = center
			brand.update()

	def sync_album_scroll_bar(self, *args):
		bar = getattr(self, 'album_scroll_bar', None)
		if bar is None:
			return
		inner = self.grid.verticalScrollBar()
		with QSignalBlocker(bar):
			bar.setRange(inner.minimum(), inner.maximum())
			bar.setPageStep(inner.pageStep())
			bar.setSingleStep(inner.singleStep())
			bar.setValue(inner.value())
		bar.setVisible(self.grid.isVisible() and inner.maximum() > inner.minimum())
		self.place_album_scroll_bar()

	def place_album_scroll_bar(self):
		"""The album scrollbar rests on the frame's right band, as wide as the file browser's strip and centered in it."""
		bar = getattr(self, 'album_scroll_bar', None)
		if bar is None or not self.isAncestorOf(self.grid):
			return
		# The file browser's strip in landscape, from the window edge to its folder list. Measured inside the sidebar,
		# since it slides away in portrait, and without portrait's wider outer margin, so both layouts match.
		sidebar = self.brand.parentWidget()
		strip = self.contentsMargins().left() + self.tree.mapTo(sidebar, QPoint(round(self.tree.well_rect().left()), 0)).x()
		self.window_frame.merge_right(bar, strip)
		# Measured from where the album side rests, since it slides in portrait.
		resting_gap = self.contentsMargins().right() + self.outer_layout.contentsMargins().right()
		grid_gap = self.library_area.width() - self.grid.mapTo(self.library_area, QPoint(self.grid.width(), 0)).x()
		# The albums end at the opening's edge, so none slide under the band.
		self.grid.setViewportMargins(0, 0, max(0, strip - resting_gap - grid_gap), 0)
		option = QStyleOptionSlider()
		bar.initStyleOption(option)
		groove = bar.style().subControlRect(QStyle.CC_ScrollBar, option, QStyle.SC_ScrollBarGroove, bar)
		# It moves with the album side and starts below the floating header panel.
		library_right = self.library_area.mapTo(self, QPoint(self.library_area.width(), 0)).x()
		left = library_right + resting_gap - round(strip / 2 + groove.center().x())
		viewport = self.grid.viewport()
		top = viewport.mapTo(self, QPoint(0, self.grid.top_inset)).y()
		bottom = viewport.mapTo(self, QPoint(0, viewport.height())).y()
		bar.setGeometry(left, top, bar.sizeHint().width(), max(1, bottom - top))
		bar.raise_()
		self.window_frame.raise_grips()

	def shrink_album_side_room(self, album_margins, frame_room):
		"""Below a width, the room beside an opened album shrinks as fast as the window narrows, down to a sliver.
		The album's own side room goes first, then the page's margin."""
		presentation = self.album_presentation
		front = presentation.front
		body = front.body_rect()
		face_inset = max(0, floor(min(body.left(), front.width() - body.right())))
		full_room = frame_room + ALBUM_PAGE_SIDE + PORTRAIT_SIDE_ROOM + face_inset
		squeeze = max(0, ALBUM_ROOM_SHRINK_WIDTH - self.width())
		room = max(MIN_ALBUM_SIDE_ROOM, full_room - squeeze)
		# What the page and the album give up; past both, the case reaches over its own margins.
		adjustable = room - frame_room - face_inset
		page_room = max(0, min(ALBUM_PAGE_SIDE, adjustable))
		# The case can use its own margins, but never so much that it is cut by the page's edge.
		presentation_room = max(-face_inset, min(PORTRAIT_SIDE_ROOM, adjustable - page_room))
		album_margins.setLeft(page_room)
		if presentation.side_room != presentation_room:
			presentation.side_room = presentation_room
			presentation.arrange_later()

	def place_album_header(self):
		if not hasattr(self, 'album_page'):
			return
		if not self.is_android:
			panel = self.header_panel
			covered = self.header_top_gap
			if panel is not None:
				# Without the app's own frame, the header floats over the albums on a raised panel.
				margins = self.library_layout.contentsMargins()
				height = panel.sizeHint().height()
				panel.setGeometry(margins.left(), margins.top(), max(0, self.library_area.width() - margins.left()), height)
				panel.raise_()
				covered += height
			self.grid.set_top_inset(covered)
			album_margins = self.album_page.layout().contentsMargins()
			album_margins.setTop(covered)
			if self.window_frame is not None:
				# An opened album keeps the same room to the opening's edges on both sides, clear of the scrollbar.
				opening_left, opening_right = self.window_frame.backdrop.opening_sides()
				page_left = self.album_page.mapTo(self, QPoint()).x()
				page_right = page_left + self.album_page.width()
				self.shrink_album_side_room(album_margins, page_left - opening_left)
				left_room = page_left + album_margins.left() - opening_left
				album_margins.setRight(max(0, page_right - opening_right + left_room))
			self.album_page.layout().setContentsMargins(album_margins)
			return
		height = self.album_header.minimumHeight()
		left = self.library_layout.contentsMargins().left()
		self.album_header.setGeometry(left, 0, max(0, self.library_area.width() - left), height)
		self.album_content.setContentsMargins(0, height + self.library_layout.spacing(), 0, 0)

	def now_playing_limits(self):
		panel = self.now_playing
		splitter = self.browser_splitter
		other = panel.content.layout().sizeHint().height() - panel.cover.height()
		minimum = max(MINIMUM_TOUCH_TARGET, other)
		room = splitter.contentsRect().height() - self.tree.minimumHeight() - splitter.handleWidth()
		if panel.resizable:
			return minimum, min(panel.maximumHeight(), room)
		return minimum, max(minimum, min(other + panel.cover.heightForWidth(panel.width()), room))

	def set_now_playing_height(self, height):
		minimum, maximum = self.now_playing_limits()
		height = max(minimum, min(maximum, height))
		panel = self.now_playing
		if panel.resizable:
			self.browser_splitter.setSizes([self.browser_splitter.contentsRect().height() - height, height])
		else:
			# Full height lets the case follow the sidebar's width again; anything less is the reader's choice.
			other = panel.content.layout().sizeHint().height() - panel.cover.height()
			panel.set_cover_limit(None if height >= maximum else height - other)

	def drag_now_playing(self, delta):
		self.split_animation.stop()
		self.cover.resizing = True
		self.pending_split_drag += delta
		if not self.split_drag_timer.isActive():
			self.split_drag_timer.start()

	def apply_now_playing_drag(self):
		self.split_drag_timer.stop()
		distance, self.pending_split_drag = self.pending_split_drag, 0.0
		self.set_now_playing_height(self.now_playing.height() - round(distance))

	def finish_now_playing_resize(self):
		self.cover.resizing = False
		self.cover.update()

	def settle_now_playing(self, velocity):
		self.apply_now_playing_drag()
		minimum, maximum = self.now_playing_limits()
		if abs(velocity) >= NOW_PLAYING_FLICK_SPEED:
			target = maximum if velocity < 0 else minimum
		elif self.cover.height() > 0 and self.cover.image_rect().height() <= NOW_PLAYING_SNAP_SHUT:
			# A case this small is too little to look at or click; tidy it away rather than leave a crumb.
			target = minimum
		else:
			self.finish_now_playing_resize()
			return
		self.split_animation.stop()
		self.split_animation.setStartValue(float(self.now_playing.height()))
		self.split_animation.setEndValue(float(target))
		self.split_animation.start()

	def pinch_albums(self, scale, started):
		if started:
			self.pinch_scale = self.album_size.value()
			self.album_size.setSliderDown(True)
		self.album_size.setValue(round(self.pinch_scale * scale))

	def finish_album_pinch(self):
		self.album_size.setSliderDown(False)
		self.apply_album_size()

	def update_compact_navigation(self):
		library = self.compact_mode and self.workspace.page == 'library'
		from thickness_growth import show_with_grow
		self.place_settings_button()
		if library and not self.is_android:
			show_with_grow(self.back_button)
		else:
			self.back_button.hide()
		if not self.is_android:
			header = self.header_panel or self.album_header
			header.setVisible(not self.compact_mode or self.workspace.page == 'library')
		self.update_album_shortcut()
		self.transport.arrange()
		searching = self.search_open()
		self.back_action.setEnabled(library or searching)
		self.escape_action.setEnabled(library or searching or (not self.compact_mode and self.viewed_album is not None))
		self.back_button.setAccessibleName('Back to albums' if self.viewed_album is not None else 'Back to file browser')

	def update_album_shortcut(self):
		"""Only offer the album button when the Now Playing case isn't there to click."""
		if not hasattr(self, 'transport') or getattr(self, 'album_shortcut_held', False):
			return
		browsing = self.compact_mode and self.workspace.page == 'browser'
		case_clickable = self.now_playing.isVisible() and self.cover.height() >= MINIMUM_TOUCH_TARGET
		playing = self.queue[self.queue_index][1] if 0 <= self.queue_index < len(self.queue) else None
		# The playing album's track list is already open on the album page.
		showing_playing = (playing is not None and self.viewed_album is not None
						and self.viewed_album.folder == playing.folder and not browsing)
		self.transport.set_album_wanted(not (browsing and case_clickable) and not showing_playing)

	def search_open(self):
		return self.tree.search_bar.expanded and self.tree.isVisible()

	def navigate_back(self):
		if self.search_open():
			# Back and Esc close an open folder search before they leave the page.
			self.tree.search_bar.set_expanded(False)
		elif self.viewed_album is not None and (not self.compact_mode or self.workspace.page == 'library'):
			self.close_album()
		elif self.compact_mode and self.workspace.page == 'library':
			self.show_compact_browser()

	def show_compact_browser(self):
		if not self.compact_mode:
			return
		self.workspace.set_page('browser')
		self.update_compact_navigation()
		self.tree.setFocus()

	def show_compact_library(self):
		if self.compact_mode:
			self.workspace.set_page('library')
			self.update_compact_navigation()

	def open_compact_folder(self, index):
		if self.compact_mode and index.isValid():
			self.show_albums()
			self.show_compact_library()

	def eventFilter(self, watched, event):
		kind = event.type()
		if kind in GEOMETRY_EVENTS:
			self.follow_geometry(watched, kind)
		elif kind not in BROWSING_EVENTS:
			return super().eventFilter(watched, event)
		if (kind == QEvent.KeyPress and isinstance(watched, QWidget) and watched.window() is self
				and not isinstance(watched, QLineEdit)):
			key = event.key()
			navigation = (Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down,
						Qt.Key_Home, Qt.Key_End, Qt.Key_PageUp, Qt.Key_PageDown, Qt.Key_Return, Qt.Key_Enter)
			item_view = watched in (self.tree, self.grid, self.album_table)
			if (key in navigation or (key == Qt.Key_Space and event.modifiers() != Qt.NoModifier)
					or (item_view and key not in (Qt.Key_Space, Qt.Key_Escape, Qt.Key_Back))):
				event.accept()
				return True
		if kind in (QEvent.Wheel, QEvent.MouseButtonPress, QEvent.KeyPress):
			self.cancel_browsing_restore()
		return super().eventFilter(watched, event)

	def follow_geometry(self, watched, kind):
		resized_or_moved = kind in (QEvent.Move, QEvent.Resize)
		if watched is getattr(self, 'album_header', None):
			self.place_album_scale_icon()
		if kind == QEvent.Resize and watched in (self.library_area, getattr(self, 'album_page', None)):
			self.place_album_header()
		if not resized_or_moved and watched is getattr(self, 'album_scroll_bar', None):
			self.place_album_header()
		if watched is getattr(self, 'grid', None):
			self.sync_album_scroll_bar()
		if kind == QEvent.Move and watched is self.library_area:
			self.place_album_scroll_bar()
			self.place_album_header()
		if resized_or_moved and watched in (self.tree.search_bar, self.tree, self.browser_splitter, self.brand):
			self.fit_browser_to_logo()
			self.place_settings_button()
			self.place_album_scroll_bar()

	def update_button_sizes(self):
		scale = button_scale()
		# Initial stylesheet polish can restore the constructor's minimum size.
		# Finish it before applying the user's fixed transport dimensions.
		for widget in self.findChildren(QWidget):
			if isinstance(widget, (QPushButton, ThemedComboBox)):
				widget.ensurePolished()
				widget.updateGeometry()
		skip_face = TRANSPORT_SKIP_HEIGHT
		for button, base in ((self.play, TRANSPORT_PLAY_HEIGHT), (self.previous, TRANSPORT_SKIP_HEIGHT),
							(self.next, TRANSPORT_SKIP_HEIGHT), (self.album_button, TRANSPORT_SKIP_HEIGHT),
							(self.back_button, TRANSPORT_SKIP_HEIGHT)):
			base = max(base, MINIMUM_TOUCH_TARGET - 2 * CONTROL_HEADROOM) if self.is_android else base
			face = round(base * scale / 2) * 2
			button.setFixedHeight(face + 2 * CONTROL_HEADROOM + 2 * BUTTON_SHADOW)
			if button is self.next:
				skip_face = face
		self.seek.set_groove_height(skip_face)
		if self.is_android:
			self.settings_button.setFixedWidth(round(ANDROID_SETTINGS_BUTTON_WIDTH * scale) + 2 * CONTROL_HEADROOM)
		self.fit_browser_to_logo()
		self.place_settings_button()
		self.place_album_scroll_bar()
		if self.is_android:
			self.sort_albums.setFixedHeight(self.sort_albums.sizeHint().height())
		else:
			# The header's raised buttons get the same face height as the skip buttons.
			header_height = skip_face + 2 * BUTTON_SHADOW + CONTROL_HEADROOM
			self.sort_albums.setFixedHeight(header_height)
		self.album_header.refresh()
		self.place_album_header()
		self.align_header_to_window_buttons()
		self.transport.arrange()
		self.album_presentation.arrange()

	def refresh_audio_output(self):
		if self.closing or self.playback_shutdown:
			return
		device = selected_output()
		if device != self.audio.device():
			# Keep the player, track position, volume and paused/playing state.
			self.audio.setDevice(device)

	def choose_folder(self):
		folder = choose_music_directory(self, 'Choose music library root', self.current_folder or music_directory())
		if folder:
			self.select_folder(Path(folder))

	def poll_optical_discs(self):
		if self.closing or self.disc_monitor is not None or self.pending_eject is not None:
			return
		monitor = DiscMonitor(self)
		self.disc_monitor = monitor
		self.scanners.add(monitor)
		monitor.result.connect(self.update_optical_discs)
		def finished():
			self.disc_monitor = None
			self.scanner_finished(monitor)
		monitor.finished.connect(finished)
		monitor.start()

	def update_optical_discs(self, discs):
		if self.closing or self.pending_eject is not None:
			return
		incoming = {str(Path(disc.root)): disc for disc in discs}
		if incoming == self.optical_discs:
			return
		previous = self.optical_discs
		self.optical_discs = incoming
		current = str(self.current_folder) if self.current_folder else ''
		# Keep the outgoing row's icon/text until it has slid behind the clip.
		# Disable its actions immediately, since the media is already gone.
		self.disc_list.setEnabled(bool(incoming))
		if incoming:
			with QSignalBlocker(self.disc_list):
				self.disc_list.clear()
				for root, disc in incoming.items():
					drive = Path(root).drive
					item = QListWidgetItem('Disc Drive' + (f' ({drive})' if drive else ''))
					item.setData(Qt.UserRole, root)
					item.setToolTip(disc.title)
					self.disc_list.addItem(item)
					if root == current:
						self.disc_list.setCurrentItem(item)
			self.disc_list.sync_buttons()
		row_height = self.disc_list.sizeHintForRow(0) if incoming else 0
		self.disc_panel.reveal(min(3, len(incoming)) * row_height + 10 if incoming else 0)
		if self.queue and 0 <= self.queue_index < len(self.queue):
			track = self.queue[self.queue_index][0]
			disc = incoming.get(str(Path(track.cd_source))) if track.cd_source else None
			data_root = next((root for root in previous if track.path.is_relative_to(Path(root))), None)
			audio_removed = track.cd_source and (disc is None or disc.identity != track.cd_disc_id)
			data_removed = data_root and previous.get(data_root) != incoming.get(data_root)
			if audio_removed or data_removed:
				self.cd_request += 1
				self.cd_loading = False
				for worker in self.scanners:
					if isinstance(worker, DiscReader):
						worker.requestInterruption()
				self.player.stop()
				self.player.setSource(QUrl())
				self.queue = []
				self.queue_index = -1
				self.track_title.setText('')
				self.setWindowTitle(APP_NAME)
				self.update_now_playing_cover()
				self.set_controls()
				self.theme_from_now_playing()
				self.statusBar().showMessage('The CD was removed or changed.')
		if current in previous and previous.get(current) != incoming.get(current):
			if current in incoming:
				self.scan(Path(current))
			else:
				folder = Path(str(self.settings.value('folder', self.settings.value('browser_root', Path.home() / 'Music'))))
				self.scan(folder)

	def finish_disc_animation(self):
		if not self.optical_discs and self.disc_panel.height() == 0:
			with QSignalBlocker(self.disc_list):
				self.disc_list.clear()
			self.disc_list.sync_buttons()

	def select_optical_disc(self, current, previous=None):
		if current is not None:
			with QSignalBlocker(self.tree.selectionModel()):
				self.tree.clearSelection()
			self.scan(Path(current.data(Qt.UserRole)))

	def eject_optical_disc(self, root):
		if root not in self.optical_discs or self.pending_eject is not None:
			return
		self.player.pause()
		position = self.player.position()
		index = self.queue_index
		track = self.queue[index][0] if 0 <= index < len(self.queue) else None
		from_disc = track is not None and (str(Path(track.cd_source)) == root if track.cd_source
										else track.path.is_relative_to(Path(root)))
		self.pending_eject = root
		self.cd_request += 1
		self.cd_loading = False
		if from_disc:
			self.player.setSource(QUrl())  # Release a data CD's open audio file.
		button = self.disc_list.buttons.get(root)
		if button is not None:
			button.setEnabled(False)
		def uses_drive(worker):
			return (isinstance(worker, DiscMonitor)
					or isinstance(worker, DiscReader) and str(Path(worker.track.cd_source)) == root
					or isinstance(worker, Scanner) and worker.folder.is_relative_to(Path(root)))
		readers = [worker for worker in self.scanners if uses_drive(worker)]
		for worker in readers:
			worker.requestInterruption()
		self.statusBar().showMessage('Pausing and releasing Disc Drive...', 0)
		def begin_eject():
			if self.closing or self.pending_eject != root:
				return
			if any(worker.isRunning() for worker in self.scanners if uses_drive(worker)):
				QTimer.singleShot(40, begin_eject)
				return
			worker = DiscEjector(root, self)
			self.disc_ejector = worker
			self.scanners.add(worker)
			def result(ok, message):
				self.pending_eject = None
				if self.closing:
					return
				if ok:
					self.update_optical_discs([disc for drive, disc in self.optical_discs.items() if drive != root])
					self.statusBar().showMessage('Disc ejected.', 5000)
				else:
					if button is not None:
						button.setEnabled(True)
					if from_disc and self.queue_index == index:
						self.play_index(index, autoplay=False, position=position)
					self.statusBar().showMessage('Could not eject disc: ' + message)
			worker.result.connect(result)
			def finished():
				self.disc_ejector = None
				self.scanner_finished(worker)
			worker.finished.connect(finished)
			worker.start()
		QTimer.singleShot(100, begin_eject)

	def select_folder(self, folder, selected=None):
		# Whatever opens now wins over a saved folder that is still being reached.
		self.folder_probe.cancel()
		self.library_retry.stop()
		if self.library_waiting is not None and self.library_retry_delay != LIBRARY_RETRY_FIRST:
			self.statusBar().clearMessage()  # The "can't reach" note no longer applies.
		self.library_waiting = None
		folder = Path(folder).resolve()
		selected = Path(selected).resolve() if selected is not None else folder
		if not filesystem_path(selected).is_dir() or not selected.is_relative_to(folder):
			selected = folder
		# Only choosing a library changes the root; browsing children keeps it.
		with QSignalBlocker(self.tree.selectionModel()):
			root_index = self.files.setRootPath(str(folder))
			self.tree.setRootIndex(root_index)
			index = self.files.index(str(selected))
			ancestor = index.parent()
			while ancestor.isValid() and ancestor != root_index:
				self.tree.expand(ancestor)
				ancestor = ancestor.parent()
			self.tree.setCurrentIndex(index)
			self.tree.scrollTo(index)
		self.settings.setValue('browser_root', str(folder))
		self.library_opened = True
		self.scan(selected)
		self.schedule_browsing_restore()

	def show_folder_menu(self, position):
		index = self.tree.indexAt(position)
		if not index.isValid() or self.is_android:
			return
		folder = Path(self.files.filePath(index))
		if not filesystem_path(folder).is_dir():
			return
		self.folder_menu_path = folder
		self.folder_menu.popup(self.tree.viewport().mapToGlobal(position))

	def open_in_file_manager(self, folder, selected_file=None):
		if folder is None:
			return
		try:
			if not filesystem_path(folder).is_dir():
				raise OSError('The folder is no longer available.')
			if sys.platform == 'win32':
				path = filesystem_path(folder) if any(part.endswith(('.', ' ')) for part in folder.parts) else folder
				if selected_file is not None and filesystem_path(selected_file).is_file():
					# A plain string keeps Explorer's unusual /select,"path" quoting intact.
					subprocess.Popen(f'explorer.exe /select,"{selected_file}"')
				else:
					subprocess.Popen(['explorer.exe', str(path)])
			elif not QDesktopServices.openUrl(QUrl.fromLocalFile(str(folder))):
				raise OSError('Could not open the file manager.')
		except OSError as error:
			self.statusBar().showMessage(f'Unable to open folder: {error}')

	def folder_selected(self, current, previous):
		# Before the saved library opens, the tree can pick its first entry by itself; that must not replace the saved folder.
		if self.first_run_needed or not getattr(self, 'library_opened', False):
			return
		path = self.files.filePath(current)
		if path:
			with QSignalBlocker(self.disc_list):
				self.disc_list.clearSelection()
				self.disc_list.setCurrentItem(None)
			self.scan(Path(path))

	def scan(self, folder):
		self.show_albums()
		self.current_folder = Path(folder)
		if str(Path(folder)) not in self.optical_discs:
			self.settings.setValue('folder', str(folder))
			with QSignalBlocker(self.disc_list):
				self.disc_list.clearSelection()
				self.disc_list.setCurrentItem(None)
		self.generation += 1
		generation = self.generation
		for scanner in self.scanners:
			if isinstance(scanner, Scanner) and scanner is not self.resume_scanner:
				scanner.requestInterruption()
		self.grid.clear()
		self.clear_case_cache()
		self.case_prefetch_rows.clear()
		self.case_prefetch_timer.stop()
		self.albums = []
		self.count_label.setText('Scanning folders…')
		self.set_controls()
		scanner = Scanner(folder, self)
		scanner.result.connect(lambda albums, skipped: self.scan_complete(generation, albums, skipped))
		scanner.progress.connect(lambda count: self.scan_progress(generation, count))
		scanner.failed.connect(lambda message: self.scan_failed(generation, message))
		scanner.finished.connect(lambda: self.scanner_finished(scanner))
		self.scanners.add(scanner)
		scanner.start()

	def scan_progress(self, generation, count):
		if generation == self.generation:
			self.count_label.setText(f'Scanning… {count} album folders found')

	def scan_failed(self, generation, message):
		if generation == self.generation:
			self.count_label.setText(f'Unable to scan: {message}')

	def scanner_finished(self, scanner):
		self.scanners.discard(scanner)
		if scanner is self.resume_scanner:
			self.resume_scanner = None
		scanner.deleteLater()
		if self.closing and not self.scanners:
			self.close()
			# The window was already hidden while it waited, so closing it no longer counts as the last window closing.
			QApplication.quit()

	def scan_complete(self, generation, albums, skipped):
		if generation != self.generation or self.closing:
			return
		self.albums = albums
		self.apply_album_sort()
		self.schedule_icon_prefetch()
		self.count_label.setText(f'{len(albums)} albums' if albums else 'No music found.')
		self.set_controls()
		if self.queue_index >= 0:
			queued_folder = self.queue[self.queue_index][1].folder
			for index, album in enumerate(albums):
				if album.folder == queued_folder:
					self.grid.setCurrentRow(index)
					break
		if self.album_to_reveal is not None and self.reveal_album_in_grid(self.album_to_reveal):
			self.album_to_reveal = None
		self.schedule_browsing_restore()
		reconnected, self.library_reconnected = getattr(self, 'library_reconnected', False), False
		if skipped:
			self.statusBar().showMessage(f'{len(skipped)} inaccessible folders skipped. {skipped[0]}')
		elif reconnected:
			self.statusBar().showMessage('Music folder connected.', 4000)
		else:
			self.statusBar().clearMessage()

	def clear_case_cache(self, sources=True):
		self.case_icon_cache.clear()
		self.case_cache_bytes['icons'] = 0
		if sources:
			self.case_source_cache.clear()
			self.case_cache_bytes['sources'] = 0
			self.case_generation += 1
			self.case_loader.keep_only(self.case_generation, ())
		self.case_prefetch_signature = None

	def cache_case_pixmap(self, cache, kind, index, pixmap):
		cache[index] = pixmap
		self.case_cache_bytes[kind] += pixmap.width() * pixmap.height() * pixmap.depth() // 8
		while len(cache) > 1 and self.case_cache_bytes[kind] > 48 * 1024 * 1024:
			_, removed = cache.popitem(last=False)
			self.case_cache_bytes[kind] -= removed.width() * removed.height() * removed.depth() // 8

	def case_icon_target(self):
		ratio = self.grid.devicePixelRatioF()
		size = self.grid.iconSize()
		return QSize(round(size.width() * ratio), round(size.height() * ratio))

	def album_icon(self, row):
		item = self.grid.item(row)
		if item is None:
			return self.case_placeholder
		index = item.data(Qt.UserRole)
		icon = self.case_icon_cache.get(index)
		if icon is None:
			source = self.case_source_cache.get(index)
			if source is None:
				self.request_case(index)
				return self.loading_case_icon()
			self.case_source_cache.move_to_end(index)
			ratio = self.grid.devicePixelRatioF()
			icon = QPixmap.fromImage(source.scaled(self.case_icon_target(), Qt.KeepAspectRatio, Qt.SmoothTransformation))
			icon.setDevicePixelRatio(ratio)
			self.cache_case_pixmap(self.case_icon_cache, 'icons', index, icon)
		self.case_icon_cache.move_to_end(index)
		return icon

	def request_case(self, index):
		if not 0 <= index < len(self.albums):
			return
		album = self.albums[index]
		artwork = album.thumbnail or album.artwork
		tray_source = album.thumbnail if self.is_android and album.thumbnail else album.artwork
		target = self.case_icon_target()
		self.case_loader.request(self.case_generation, index, (artwork, tray_source, (target.width(), target.height())))

	def case_loaded(self, result):
		generation, index, prepared = result
		self.case_loader.finished(generation, index)
		if generation != self.case_generation or self.closing or not 0 <= index < len(self.albums):
			return
		album = self.albums[index]
		if prepared.source is None:
			source = cd_case_image(album.thumbnail or album.artwork, album.title,
								case_ink_style(self.artist_handwriting(album.folder.parent)),
								str(album.folder), prepared.tray or '')
		else:
			width, height = prepared.source_size
			source = QImage(prepared.source, width, height, width * 4, QImage.Format_RGBA8888).copy()
			source.setDevicePixelRatio(CASE_PIXMAP_SIZE.width() / CASE_WIDTH)
			target = self.case_icon_target()
			if prepared.icon_size == fitted_size(prepared.source_size, (target.width(), target.height())):
				width, height = prepared.icon_size
				icon = QPixmap.fromImage(QImage(prepared.icon, width, height, width * 4, QImage.Format_RGBA8888))
				icon.setDevicePixelRatio(self.grid.devicePixelRatioF())
				self.cache_case_pixmap(self.case_icon_cache, 'icons', index, icon)
		self.cache_case_pixmap(self.case_source_cache, 'sources', index, source)
		if not self.case_repaint_timer.isActive():
			self.case_repaint_timer.start()
		row = self.case_prefetch_index_rows.get(index)
		if row is not None:
			self.case_prefetch_rows.append(row)
			if not self.case_prefetch_timer.isActive():
				self.case_prefetch_timer.start(8)

	def loading_case_icon(self):
		target = self.case_icon_target()
		key = (target.width(), target.height())
		icon = self.case_loading_icons.get(key)
		if icon is None:
			image = cd_case_image(b'', '', case_ink_style())
			icon = QPixmap.fromImage(image.scaled(target, Qt.KeepAspectRatio, Qt.SmoothTransformation))
			icon.setDevicePixelRatio(self.grid.devicePixelRatioF())
			self.case_loading_icons = {key: icon}
			self.grid.loading_icon = icon
			self.grid.loading_icon_key = icon.cacheKey()
		return icon

	def schedule_icon_prefetch(self, *args):
		if not self.grid.count() or not self.grid.isVisible():
			return
		columns = self.grid.layout_columns
		pitch = max(1, self.grid.row_pitch())
		first_row = max(0, self.grid.verticalScrollBar().value() // pitch - 1)
		rows = self.grid.viewport().height() // pitch + 4
		signature = (first_row, rows, columns, self.grid.count(), self.grid.iconSize().width())
		if signature == self.case_prefetch_signature:
			return
		self.case_prefetch_signature = signature
		self.case_prefetch_rows = deque(range(first_row * columns, min(self.grid.count(), (first_row + rows) * columns)))
		self.case_prefetch_index_rows = {}
		for row in self.case_prefetch_rows:
			item = self.grid.item(row)
			if item is not None:
				self.case_prefetch_index_rows[item.data(Qt.UserRole)] = row
		wanted = self.case_prefetch_index_rows
		self.case_loader.keep_only(self.case_generation, wanted)
		for index in wanted:
			if index not in self.case_source_cache:
				self.request_case(index)
		# Room for every prefetched case plus a screen of history, so prebaking never evicts what is visible.
		self.grid.baked_limit = max(48, len(self.case_prefetch_rows) * 2)
		if not self.case_prefetch_timer.isActive():
			self.case_prefetch_timer.start(8)

	def prefetch_album_icon(self):
		if self.closing or not self.grid.isVisible():
			self.case_prefetch_rows.clear()
			return
		if self.is_android and QScroller.scroller(self.grid.viewport()).state() != QScroller.Inactive:
			self.case_prefetch_timer.start(120)  # Keep the finger's frames free.
			return
		while self.case_prefetch_rows:
			row = self.case_prefetch_rows.popleft()
			item = self.grid.item(row)
			if item is None:
				continue
			index = item.data(Qt.UserRole)
			if index not in self.case_source_cache:
				self.request_case(index)
				continue  # Its prebake waits for the loader, which restarts this timer.
			loaded = index not in self.case_icon_cache
			if loaded:
				self.album_icon(row)
			if self.grid.prebake(row) or loaded:
				break
		if self.case_prefetch_rows:
			self.case_prefetch_timer.start(8)
		elif self.is_android:
			self.theme_prepare_timer.start()

	def custom_order_key(self):
		identity = str(self.current_folder).replace('\\', '/').casefold()
		return 'album_custom_order/' + hashlib.sha256(identity.encode('utf-8')).hexdigest()

	def change_album_sort(self):
		if self.isVisible():
			self.cancel_browsing_restore()
		self.settings.setValue('album_sort', self.sort_albums.currentData())
		if self.current_folder is not None:
			self.apply_album_sort()
			self.set_controls()

	def change_album_size(self, percent):
		if self.isVisible():
			self.cancel_browsing_restore()
		self.settings.setValue('album_scale', percent)
		self.album_size.setToolTip(f'Album size: {percent}%')
		if self.album_size.isSliderDown():
			if not self.album_scale_timer.isActive():
				self.album_scale_timer.start()
		else:
			self.apply_album_size()

	def apply_album_size(self):
		self.album_scale_timer.stop()
		percent = self.album_size.value()
		if self.grid.iconSize().width() == round(328 * percent / 100):
			return
		self.clear_case_cache(sources=False)
		self.grid.set_album_scale(percent)
		self.schedule_icon_prefetch()

	def apply_album_sort(self):
		selected = self.grid.currentItem()
		selected_folder = self.albums[selected.data(Qt.UserRole)].folder if selected is not None else None
		mode = self.sort_albums.currentData()
		alphabetical = lambda album: (natural_key(album.title), natural_key(album.folder))
		if mode == 'custom':
			saved = self.settings.value(self.custom_order_key(), [])
			if isinstance(saved, str):
				saved = [saved]
			positions = {path: index for index, path in enumerate(saved)}
			key = lambda album: (positions.get(str(album.folder), len(positions)), alphabetical(album))
		elif mode in ('oldest', 'newest'):
			direction = 1 if mode == 'oldest' else -1
			key = lambda album: (not bool(album.release_date),
				direction * int(album.release_date.replace('-', '') or 0), alphabetical(album))
		else:
			key = alphabetical
		self.albums.sort(key=key)
		self.grid.clear()
		self.clear_case_cache()
		for index, album in enumerate(self.albums):
			item = QListWidgetItem(self.case_placeholder, '')
			item.setData(Qt.AccessibleTextRole, f'{album.title}, {album.artist}')
			item.setData(Qt.UserRole, index)
			self.grid.addItem(item)
			if album.folder == selected_folder:
				self.grid.setCurrentItem(item)
		self.grid.set_custom_order(mode == 'custom')
		if self.viewed_album is not None:
			self.grid.suppressed_album = next((index for index, album in enumerate(self.albums)
											if album.folder == self.viewed_album.folder), None)
			self.grid.viewport().update()

	def save_custom_order(self):
		paths = [str(self.albums[self.grid.item(row).data(Qt.UserRole)].folder)
				for row in range(self.grid.count())]
		self.settings.setValue(self.custom_order_key(), paths)
		self.set_controls()

	def artist_handwriting(self, artist_folder):
		fonts = QApplication.instance().property('handwritingFonts') or []
		if not fonts:
			return QFont(QApplication.instance().property('handwritingFamily') or 'cursive')
		identity = str(Path(artist_folder).resolve()).replace('\\', '/').casefold()
		digest = hashlib.sha256(identity.encode('utf-8')).hexdigest()
		self.settings.beginGroup('artist_handwriting')
		try:
			saved = self.settings.value(digest)
			chosen = next((font for font in fonts if font['id'] == saved), None)
			if chosen is None:
				used = {self.settings.value(key) for key in self.settings.childKeys()}
				offset = int(digest[:8], 16) % len(fonts)
				choices = fonts[offset:] + fonts[:offset]
				chosen = next((font for font in choices if font['id'] not in used), choices[0])
				self.settings.setValue(digest, chosen['id'])
		finally:
			self.settings.endGroup()
		font = QFont(chosen['family'])
		font.setStyleName(chosen['style'])
		return font

	def show_albums(self, play_sound=True):
		if play_sound and self.viewed_album is not None:
			play_case_sound('close')
		self.stop_view_fade()
		self.grid.suppressed_album = None
		self.grid.viewport().update()
		self.album_page.hide()
		self.set_album_backdrop_opacity(1)
		self.library_pages.setCurrentIndex(0)
		self.viewed_album = None
		self.sync_now_playing_cover()
		self.update_album_header_controls()
		self.grid.setFocus()

	def close_album(self):
		album = self.viewed_album
		layer = self.album_presentation.drop_flight_layer()
		end, end_angle = (self.now_playing_case_placement(NOW_PLAYING_LANDING_SHARE) if self.is_playing_album(album) else None), 0.0
		to_now_playing = end is not None
		if layer is not None and not to_now_playing:
			layer.release()
		if not to_now_playing:
			end, end_angle = self.grid_case_placement(album) if album is not None else (None, 0.0)
		if end is None:
			self.show_albums()
			return
		play_case_sound('close')
		presentation = self.album_presentation
		front = presentation.front
		start = front.image_rect().translated(QPointF(front.mapToGlobal(QPoint())))
		booklet = presentation.booklet
		paper = booklet.grab() if booklet.isVisible() else None
		to_screen = QPointF(presentation.mapToGlobal(QPoint()))
		paper_rect = QRectF(booklet.geometry()).translated(to_screen)
		tucked_rect = presentation.tucked_paper_rect().translated(to_screen)
		self.end_case_flight(album)
		if to_now_playing:
			self.cover.flight_hidden = True
			self.cover.update()
		flight = CaseFlight(self if to_now_playing else self.library_pages, front.pixmap, front.sheen_key,
			self.cover if to_now_playing else self.grid.viewport(), start,
			front.flight_angle, end, end_angle, paper, paper_rect, tucked_rect, presentation.paper_opacity.opacity(),
			presentation.progress)
		flight.into_now_playing = to_now_playing
		self.case_flights[album.folder] = flight
		index = self.album_index(album)
		if not to_now_playing:
			self.grid.flying_albums.add(index)
		flight.landed.connect(lambda: self.case_landed(album, index, flight))
		backdrop = self.library_opacity.opacity()
		self.show_albums(play_sound=False)
		flight.raise_()
		self.set_album_backdrop_opacity(backdrop)
		self.fade_album_backdrop(1.0)

	def case_landed(self, album, index, flight):
		if self.case_flights.get(album.folder) is flight:
			del self.case_flights[album.folder]
		if flight.into_now_playing:
			self.cover.flight_hidden = False
			self.cover.update()
		self.grid.flying_albums.discard(index)
		self.grid.viewport().update()

	def end_case_flight(self, album):
		flight = self.case_flights.pop(album.folder, None)
		if flight is None or not isValid(flight):
			return None
		place = flight.case_on_screen(), flight.angle()
		flight.animation.stop()
		flight.land()
		return place

	def fade_album_backdrop(self, target):
		self.stop_view_fade()
		duration = case_duration(CASE_FLIGHT_MS)
		if not duration:
			self.set_album_backdrop_opacity(target)
			return
		self.view_fade = QVariantAnimation(self)
		self.view_fade.setDuration(duration)
		start = self.library_opacity.opacity()
		self.view_fade.setStartValue(0.0)
		self.view_fade.setEndValue(1.0)
		self.view_fade.valueChanged.connect(
			lambda amount: self.set_album_backdrop_opacity(start * (1 - amount) + target * amount))
		self.view_fade.finished.connect(self.stop_view_fade)
		self.view_fade.start()

	def open_album(self, item):
		album = self.albums[item.data(Qt.UserRole)]
		if not self.album_in_now_playing(album):
			self.show_album(album)

	def show_metadata_menu(self, album, track, position, navigable=False):
		if not hasattr(self, 'metadata_menu'):
			self.metadata_menu = ThemedMenu(self)
			self.metadata_menu.setObjectName('metadataContextMenu')
			self.navigate_action = self.metadata_menu.addAction('Navigate to album')
			self.navigate_action.triggered.connect(self.navigate_to_playing_album)
			self.metadata_action = self.metadata_menu.addAction('View metadata')
			self.metadata_action.triggered.connect(self.open_metadata_editor)
			if not self.is_android:
				self.metadata_folder_action = self.metadata_menu.addAction(FILE_MANAGER_LABEL)
				self.metadata_folder_action.triggered.connect(self.open_metadata_target_folder)
		self.metadata_target = album, track
		self.navigate_action.setVisible(navigable)
		self.metadata_menu.popup(position)

	def open_metadata_target_folder(self):
		album, track = self.metadata_target
		if track is None:
			self.open_in_file_manager(album.folder)
		else:
			self.open_in_file_manager(Path(track.path).parent, track.path)

	def show_album_metadata_menu(self, position):
		item = self.grid.itemAt(position)
		if item is not None and not self.grid.away_at(position):
			self.show_metadata_menu(self.albums[item.data(Qt.UserRole)], None, self.grid.viewport().mapToGlobal(position))

	def show_track_metadata_menu(self, position):
		row = self.album_table.indexAt(position).row()
		if self.viewed_album is not None and 0 <= row < len(self.viewed_album.tracks):
			self.show_metadata_menu(self.viewed_album, self.viewed_album.tracks[row], self.album_table.viewport().mapToGlobal(position))

	def show_playing_metadata_menu(self, position):
		if 0 <= self.queue_index < len(self.queue):
			self.show_metadata_menu(self.queue[self.queue_index][1], None, self.cover.mapToGlobal(position), navigable=True)

	def navigate_to_playing_album(self):
		if not 0 <= self.queue_index < len(self.queue):
			return
		album = self.queue[self.queue_index][1]
		folder = Path(self.playing_from or album.folder.parent)
		if self.current_folder is not None and folder == Path(self.current_folder):
			if self.viewed_album is not None:
				self.close_album()
			if self.reveal_album_in_grid(album.folder):
				return
		self.album_to_reveal = album.folder
		root = self.files.filePath(self.tree.rootIndex())
		if str(folder) in self.optical_discs:
			self.scan(folder)
		elif root and folder.resolve().is_relative_to(Path(root).resolve()):
			self.select_folder(root, folder)
		else:
			self.select_folder(folder)

	def reveal_album_in_grid(self, folder):
		for row in range(self.grid.count()):
			item = self.grid.item(row)
			if self.albums[item.data(Qt.UserRole)].folder == folder:
				self.grid.setCurrentItem(item)
				self.grid.doItemsLayout()
				self.grid.scrollToItem(item, QAbstractItemView.PositionAtCenter)
				return True
		return False

	def show_open_metadata_menu(self, position, source=None):
		if self.viewed_album is not None:
			self.show_metadata_menu(self.viewed_album, None, (source or self.album_artwork).mapToGlobal(position))

	def open_metadata_editor(self):
		existing = getattr(self, 'metadata_dialog', None)
		if existing is not None:
			existing.raise_()
			existing.activateWindow()
			return
		album, track = self.metadata_target
		dialog = MetadataEditor(album, track, self)
		self.metadata_dialog = dialog
		dialog.saved.connect(self.refresh_metadata)
		dialog.saving.connect(self.prepare_metadata_save)
		dialog.saveFinished.connect(self.resume_metadata_playback)
		def finished(result):
			self.metadata_dialog = None
			dialog.deleteLater()
			if getattr(self, 'close_after_metadata', False):
				QTimer.singleShot(0, self.close)
		dialog.finished.connect(finished)
		dialog.show()

	def prepare_metadata_save(self, paths):
		self.metadata_playback = None
		if 0 <= self.queue_index < len(self.queue):
			track, album = self.queue[self.queue_index]
			if track.path in paths and not self.player.source().isEmpty():
				self.metadata_playback = track.path, self.player.position(), self.player.playbackState() == QMediaPlayer.PlayingState
				self.player.pause()
				self.player.setSource(QUrl())
				self.clear_playback_file()

	def resume_metadata_playback(self):
		state = getattr(self, 'metadata_playback', None)
		self.metadata_playback = None
		if state is not None and 0 <= self.queue_index < len(self.queue):
			path, position, playing = state
			if self.queue[self.queue_index][0].path == path:
				if getattr(self, 'close_after_metadata', False):
					self.resume_position = position
				else:
					self.play_index(self.queue_index, autoplay=False, position=position)
					if playing:
						if self.resume_position is not None:
							self.resume_play_requested = True
							self.apply_resume_position()
						else:
							self.player.play()

	def refresh_metadata(self, albums):
		refreshed = {album.folder: album for album in albums}
		targets = list(self.albums) + [album for track, album in self.queue]
		if self.viewed_album is not None:
			targets.append(self.viewed_album)
		seen = set()
		for album in targets:
			if id(album) in seen or album.folder not in refreshed:
				continue
			seen.add(id(album))
			updated = refreshed[album.folder]
			old_tracks = {track.path: track for track in album.tracks}
			tracks = []
			for track in updated.tracks:
				original = old_tracks.get(track.path, track)
				original.__dict__.update(track.__dict__)
				tracks.append(original)
			album.__dict__.update(updated.__dict__)
			album.tracks = tracks
		by_path = {track.path: track for album in albums for track in album.tracks}
		for track, album in self.queue:
			if track.path in by_path:
				track.__dict__.update(by_path[track.path].__dict__)
		if 0 <= self.queue_index < len(self.queue):
			current_track, current_album = self.queue[self.queue_index]
			if current_album.folder in refreshed:
				current_path = current_track.path
				self.queue = [(track, current_album) for track in current_album.tracks]
				self.queue_index = next(index for index, (track, album) in enumerate(self.queue) if track.path == current_path)
		scroll = self.grid.verticalScrollBar().value()
		self.apply_album_sort()
		self.grid.doItemsLayout()
		self.grid.verticalScrollBar().setValue(scroll)
		self.schedule_icon_prefetch()
		if self.viewed_album is not None and self.viewed_album.folder in refreshed:
			album = self.viewed_album
			self.populate_album_tracks(album)
			self.album_presentation.set_artwork(album.artwork, self.album_paper_colors(album.artwork))
			self.album_artwork.pixmap = cd_case_pixmap(album.artwork, album.title,
				handwriting_font=self.artist_handwriting(album.folder.parent), case_key=str(album.folder))
			self.album_artwork.update()
		if 0 <= self.queue_index < len(self.queue):
			track, album = self.queue[self.queue_index]
			self.track_title.setText(track.title)
			self.setWindowTitle(f'{APP_NAME} — {track.title}')
			self.update_now_playing_cover(album)
			self.theme_from_now_playing()
		self.set_controls()

	def open_now_playing_album(self):
		if not 0 <= self.queue_index < len(self.queue):
			return
		album = self.queue[self.queue_index][1]
		if self.album_page.isVisible() and self.viewed_album is not None and self.viewed_album.folder == album.folder:
			self.show_compact_library()
			return
		self.show_album(album, from_now_playing=True)

	def return_previous_playing_album(self, album):
		previous, self.now_playing_album = self.now_playing_album, album
		self.grid.viewport().update()
		if previous is None or album is None:
			return previous is not album
		if previous.folder == album.folder:
			return False
		cover = self.cover
		start = None if cover.opened_elsewhere or cover.flight_hidden else self.now_playing_case_placement()
		if start is None:
			return True
		index = self.album_index(previous)
		end, end_angle = self.grid_case_placement(previous) if index is not None else (None, 0.0)
		if end is not None:
			flight = CaseFlight(self, cover.pixmap(), cover.sheen_key, self.grid.viewport(), start, 0.0, end, end_angle,
				end_opacity=self.library_opacity.opacity())
			self.grid.flying_albums.add(index)
		else:
			end = self.folder_name_target(previous.folder, start.width() / start.height())
			if end is None:
				return
			flight = CaseFlight(self, cover.pixmap(), cover.sheen_key, cover, start, 0.0, end, 0.0, end_opacity=0.0)
		flight.behind = self.open_album_rects
		self.end_case_flight(previous)
		self.case_flights[previous.folder] = flight
		flight.landed.connect(lambda: self.case_landed(previous, index, flight))
		return True

	def bring_playing_album_in(self, album):
		cover = self.cover
		if album is None or cover.opened_elsewhere or cover.flight_hidden:
			return
		end = self.now_playing_case_placement(NOW_PLAYING_LANDING_SHARE)
		if end is None:
			return
		start, start_angle = self.grid_case_placement(album)
		start_opacity = self.library_opacity.opacity()
		if start is None:
			start, start_angle, start_opacity = self.folder_name_target(album.folder, end.width() / end.height()), 0.0, 0.0
		if start is None:
			return
		self.end_case_flight(album)
		flight = CaseFlight(self, cover.pixmap(), cover.sheen_key, cover, start, start_angle, end, 0.0, start_opacity=start_opacity)
		flight.into_now_playing = True
		flight.behind = self.open_album_rects
		cover.flight_hidden = True
		cover.update()
		self.case_flights[album.folder] = flight
		flight.landed.connect(lambda: self.case_landed(album, None, flight))

	def open_album_rects(self):
		if not self.album_page.isVisible():
			return []
		presentation = self.album_presentation
		front, booklet = presentation.front, presentation.booklet
		rects = [front.image_rect().translated(QPointF(front.mapToGlobal(QPoint())))]
		if booklet.isVisible():
			rects.append(QRectF(booklet.rect()).translated(QPointF(booklet.mapToGlobal(QPoint()))))
		return rects

	def folder_name_target(self, folder, case_aspect):
		tree = self.tree
		if not tree.isVisible():
			return None
		viewport = tree.viewport()
		root = tree.rootIndex()
		index = self.files.index(str(folder))
		row = tree.visualRect(index)
		while index.isValid() and index != root and row.isEmpty():
			index = index.parent()
			row = tree.visualRect(index)
		height = tree.fontMetrics().height() if row.isEmpty() else row.height()
		if row.isEmpty() or row.bottom() < 0:
			center = QPointF(viewport.width() / 2, 0)
		elif row.top() > viewport.height():
			center = QPointF(viewport.width() / 2, viewport.height())
		else:
			name_width = min(tree.fontMetrics().horizontalAdvance(self.files.fileName(index)), row.width())
			center = QPointF(row.left() + name_width / 2, row.center().y())
		target = QRectF(0, 0, height * case_aspect, height)
		target.moveCenter(center + QPointF(viewport.mapToGlobal(QPoint())))
		return target

	def album_in_now_playing(self, album):
		return self.is_playing_album(album) and self.now_playing_case_placement(NOW_PLAYING_LANDING_SHARE) is not None

	def sync_now_playing_cover(self):
		opened = self.is_playing_album(self.viewed_album)
		if self.cover.opened_elsewhere != opened:
			self.cover.opened_elsewhere = opened
			self.cover.update()

	def is_playing_album(self, album):
		return album is not None and 0 <= self.queue_index < len(self.queue) and self.queue[self.queue_index][1].folder == album.folder

	def now_playing_case_placement(self, least_visible_share=0.0):
		cover = self.cover
		if cover.pixmap().isNull() or not cover.isVisible() or cover.height() < MINIMUM_TOUCH_TARGET:
			return None
		case = cover.image_rect()
		shown = QRectF(case)
		widget = cover
		while widget.parentWidget() is not None and not widget.isWindow():
			shown = shown.translated(QPointF(widget.pos())).intersected(QRectF(widget.parentWidget().rect()))
			widget = widget.parentWidget()
		if shown.isEmpty() or shown.width() * shown.height() < least_visible_share * case.width() * case.height():
			return None
		return case.translated(QPointF(cover.mapToGlobal(QPoint())))

	def update_album_header_controls(self):
		enabled = self.viewed_album is None
		controls = [self.album_scale_control, self.sort_albums, self.tidy_button]
		if self.is_android:
			controls.append(self.settings_button)
		for control in controls:
			for widget in (control, *control.findChildren(QWidget)):
				widget.setAttribute(Qt.WA_TransparentForMouseEvents, not enabled)
		self.album_header.set_pinned(not enabled)
		if self.is_android:
			self.album_header.raise_() if enabled else self.album_header.lower()
		self.tidy_button.setEnabled(not self.grid.tidying)
		if hasattr(self, 'escape_action'):
			self.update_compact_navigation()

	def set_album_backdrop_opacity(self, amount):
		self.library_opacity.setOpacity(amount)
		self.album_size.set_paint_opacity(amount)
		for opacity in self.album_header_opacities:
			opacity.setOpacity(amount)

	def stop_view_fade(self):
		fade = getattr(self, 'view_fade', None)
		if fade is not None:
			fade.stop()
			fade.deleteLater()
			self.view_fade = None

	def show_album(self, album, play_sound=True, from_now_playing=False):
		from_now_playing = from_now_playing or self.album_in_now_playing(album)
		origin, angle, layer = None, 0.0, None
		if not self.album_page.isVisible():
			origin = self.now_playing_case_placement() if from_now_playing else None
			if origin is not None:
				layer = self.cover_layer
			else:
				origin, angle = self.grid_case_placement(album)
		flight = self.case_flights.get(album.folder)
		to_now_playing = flight is not None and isValid(flight) and flight.into_now_playing
		in_flight = self.end_case_flight(album)
		if in_flight is not None and not self.album_page.isVisible():
			origin, angle = in_flight
			layer = self.cover_layer if to_now_playing else None
		self.show_compact_library()
		if play_sound and (self.viewed_album is None or self.viewed_album.folder != album.folder):
			play_case_sound('open')
		self.stop_view_fade()
		self.viewed_album = album
		self.sync_now_playing_cover()
		self.update_album_header_controls()
		self.album_artwork.sheen_key = str(album.folder)
		self.album_presentation.set_album_title(album.title)
		self.album_presentation.set_artwork(album.artwork, self.album_paper_colors(album.artwork))
		self.grid.suppressed_album = None if layer is not None else self.album_index(album)
		self.grid.viewport().update()
		self.populate_album_tracks(album)
		if origin is None:
			self.set_album_backdrop_opacity(ALBUM_BACKDROP_OPACITY)
		else:
			self.fade_album_backdrop(ALBUM_BACKDROP_OPACITY)
		self.album_page.show()
		self.library_pages.setCurrentWidget(self.album_page)
		for flight in self.case_flights.values():
			flight.raise_()
		self.album_page.raise_()
		self.album_presentation.reveal(cd_case_pixmap(
			album.artwork, album.title, handwriting_font=self.artist_handwriting(album.folder.parent), case_key=str(album.folder)),
			origin, angle, layer)
		self.album_table.setFocus()

	def album_index(self, album):
		return next((index for index, entry in enumerate(self.albums) if entry.folder == album.folder), None)

	def grid_case_placement(self, album):
		for row in range(self.grid.count()):
			item = self.grid.item(row)
			if self.albums[item.data(Qt.UserRole)].folder != album.folder:
				continue
			cell = self.grid.visualRect(self.grid.indexFromItem(item))
			rect, angle = self.grid.case_geometry(cell, row)
			if self.grid.isVisible() and QRectF(self.grid.viewport().rect()).intersects(rect):
				return QRectF(rect).translated(QPointF(self.grid.viewport().mapToGlobal(QPoint()))), angle
			break
		return None, 0.0

	def populate_album_tracks(self, album):
		self.album_table.setRowCount(len(album.tracks))
		for row, track in enumerate(album.tracks):
			for column, value in enumerate([str(track.number or row + 1), track.title]):
				self.album_table.setItem(row, column, QTableWidgetItem(value))
		self.album_table.clearSelection()
		# The table is reused, so it would keep the last album's scroll position, clamped to this
		# album's range. With one row too many to fit, that clamp lands at the bottom.
		self.album_table.scrollToTop()
		if self.queue_index >= 0 and self.queue[self.queue_index][1].folder == album.folder:
			self.album_table.selectRow(self.queue_index)
		self.update_track_markers()

	def play_album(self, album, index):
		self.queue = [(track, album) for track in album.tracks]
		self.playing_from = self.current_folder
		self.play_index(index)

	def clear_playback_file(self):
		source = getattr(self, 'playback_file', None)
		if source is not None:
			self.playback_file = None
			source.close()
			source.deleteLater()

	def set_playback_source(self, path):
		if getattr(self, 'playback_file', None) is not None:
			self.player.setSource(QUrl())
			self.clear_playback_file()
		url = QUrl.fromLocalFile(str(path.resolve()))
		if os.name == 'nt' and any(part.endswith(('.', ' ')) for part in path.parts):
			try:
				descriptor = os.open(filesystem_path(path), os.O_RDONLY | os.O_BINARY)
			except OSError as error:
				self.playback_error(QMediaPlayer.ResourceError, str(error))
				return False
			source = QFile(self.player)
			if not source.open(descriptor, QIODevice.ReadOnly, QFile.AutoCloseHandle):
				os.close(descriptor)
				self.playback_error(QMediaPlayer.ResourceError, source.errorString())
				source.deleteLater()
				return False
			self.playback_file = source
			self.player.setSourceDevice(source, url)
		else:
			self.player.setSource(url)
		return True

	def play_index(self, index, autoplay=True, position=0, instant=False):
		if not 0 <= index < len(self.queue):
			return
		self.queue_index = index
		self.cd_request += 1
		request = self.cd_request
		self.cd_loading = False
		for worker in self.scanners:
			if isinstance(worker, DiscReader):
				worker.requestInterruption()
		track, album = self.queue[index]
		self.play_tracker.start(track, album)
		if self.viewed_album and self.viewed_album.folder == album.folder:
			self.album_table.selectRow(index)
		self.track_title.setText(track.title)
		self.update_now_playing_cover(album, instant)
		self.setWindowTitle(f'{APP_NAME} — {track.title}')
		self.resume_position = max(0, int(position)) or None
		self.resume_play_requested = False
		if track.cd_source and not cached_audio_valid(track):
			self.cd_loading = True
			self.player.stop()
			self.player.setSource(QUrl())
			reader = DiscReader(track, self)
			self.scanners.add(reader)
			def ready(path):
				if self.closing or request != self.cd_request:
					return
				self.cd_loading = False
				if not self.set_playback_source(path):
					return
				if autoplay:
					self.player.play()
				self.set_controls()
				self.statusBar().clearMessage()
			def failed(message):
				if not self.closing and request == self.cd_request:
					self.cd_loading = False
					self.set_controls()
					self.statusBar().showMessage(f'Unable to read the CD: {message}')
			reader.ready.connect(ready)
			reader.failed.connect(failed)
			reader.progress.connect(lambda value: self.statusBar().showMessage(f'Reading CD track {track.number}: {value}%', 0)
									if not self.closing and request == self.cd_request else None)
			reader.finished.connect(lambda: self.scanner_finished(reader))
			reader.start()
			self.set_controls()
			self.theme_from_now_playing()
			return
		if not self.set_playback_source(track.path):
			self.set_controls()
			return
		if autoplay:
			self.player.play()
		self.set_controls()
		self.theme_from_now_playing()

	def restore_last_session(self):
		track_path = Path(str(self.settings.value('session/track', '')))
		album_folder = Path(str(self.settings.value('session/album', '')))
		if self.queue or not filesystem_path(track_path).is_file() or not filesystem_path(album_folder).is_dir():
			return
		position = max(0, int(self.settings.value('session/position', 0)))
		scanner = Scanner(album_folder, self)
		self.resume_scanner = scanner

		def restore(albums, skipped):
			if self.closing or self.queue:
				return
			for album in albums:
				for index, track in enumerate(album.tracks):
					if track.path.resolve() == track_path.resolve():
						self.queue = [(entry, album) for entry in album.tracks]
						self.playing_from = self.current_folder
						self.show_album(album, play_sound=False)
						# Restore the resumed album's final palette immediately;
						# fades are reserved for later album changes.
						colors = self.saved_theme_colors()
						artwork = (self.cached_theme_colors(album.artwork, str(self.settings.value('artwork_theme_mode', ARTWORK_THEME_MODE_DEFAULT)))
								if self.settings.value('artwork_theme_enabled', ARTWORK_THEME_DEFAULT, type=bool) else None)
						colors.update(artwork or {})
						self.set_theme(str(self.settings.value('theme', THEME_DEFAULT)), colors, bool(artwork))
						self.play_index(index, autoplay=False, position=position, instant=True)
						for row, visible in enumerate(self.albums):
							if visible.folder == album.folder:
								self.grid.setCurrentRow(row)
								break
						self.schedule_browsing_restore()
						return

		scanner.result.connect(restore)
		scanner.finished.connect(lambda: self.scanner_finished(scanner))
		self.scanners.add(scanner)
		scanner.start()

	def apply_resume_position(self):
		if (self.resume_position is None or not self.player.isSeekable() or self.player.duration() <= 0
				or self.player.mediaStatus() not in (QMediaPlayer.LoadedMedia, QMediaPlayer.BufferedMedia,
													QMediaPlayer.BufferingMedia)):
			return
		if not self.resume_seek_scheduled:
			self.resume_seek_scheduled = True
			QTimer.singleShot(0, self.finish_resume_seek)

	def finish_resume_seek(self):
		self.resume_seek_scheduled = False
		if self.resume_position is None or not self.player.isSeekable() or self.player.duration() <= 0:
			return
		position = min(self.resume_position, self.player.duration() - 1)
		self.resume_position = None
		self.player.setPosition(position)
		self.seek.setValue(position)
		if self.resume_play_requested:
			self.resume_play_requested = False
			self.player.play()

	def save_session(self):
		if 0 <= self.queue_index < len(self.queue):
			track, album = self.queue[self.queue_index]
			self.settings.setValue('session/track', str(track.path.resolve()))
			self.settings.setValue('session/album', str(album.folder.resolve()))
			self.settings.setValue('session/position', self.resume_position if self.resume_position is not None else self.player.position())

	def save_on_background(self, state):
		if state == Qt.ApplicationActive or self.closing or self.first_run_needed:
			return
		if self.browsing_restore_attempts >= 100:
			self.save_browsing_state()
		self.save_session()
		save_session_palette(self.settings)
		self.settings.setValue('volume', self.volume.value())
		self.settings.sync()

	def save_browsing_state(self):
		expanded = []
		pending = [self.tree.rootIndex()]
		while pending:
			parent = pending.pop()
			for row in range(self.files.rowCount(parent)):
				index = self.files.index(row, 0, parent)
				if self.tree.isExpanded(index):
					expanded.append(self.files.filePath(index))
					pending.append(index)
		item = self.grid.currentItem()
		selected_album = str(self.albums[item.data(Qt.UserRole)].folder) if item is not None else ''
		state = dict(root=self.files.filePath(self.tree.rootIndex()), folder=str(self.current_folder or ''),
					expanded=expanded, browser_scroll=self.tree.verticalScrollBar().value(),
					browser_horizontal=self.tree.horizontalScrollBar().value(), album=selected_album,
					album_scroll=self.grid.verticalScrollBar().value())
		self.settings.setValue('browsing_state', json.dumps(state))

	def schedule_browsing_restore(self, *args):
		if self.browsing_restore_attempts < 100 and not self.closing:
			self.browsing_restore_timer.start()

	def cancel_browsing_restore(self, *args):
		self.browsing_restore_attempts = 100
		self.browsing_restore_timer.stop()
		self.tree.show_folders()

	def restore_browsing_state(self):
		ready = self.resume_scanner is None and not any(isinstance(scanner, Scanner) for scanner in self.scanners)
		if ready:
			self.browsing_restore_attempts += 1
		state = self.browsing_state
		root = self.files.filePath(self.tree.rootIndex())
		matches = state.get('root') == root and state.get('folder') == str(self.current_folder)
		if matches:
			for path in state.get('expanded', []):
				index = self.files.index(path)
				if index.isValid():
					self.tree.expand(index)
			selected = self.files.index(state['folder'])
			if selected.isValid():
				with QSignalBlocker(self.tree.selectionModel()):
					self.tree.setCurrentIndex(selected)
			self.tree.doItemsLayout()
			self.tree.verticalScrollBar().setValue(int(state.get('browser_scroll', 0)))
			if getattr(self.tree, 'top_snap', None) is not None:
				self.tree.top_snap.snap_now()
			self.tree.horizontalScrollBar().setValue(int(state.get('browser_horizontal', 0)))
		elif self.current_folder is not None:
			self.tree.scrollTo(self.files.index(str(self.current_folder)))
		if ready:
			album = state.get('album', '') if matches else str(self.queue[self.queue_index][1].folder) if self.queue_index >= 0 else ''
			if matches or album:
				self.grid.doItemsLayout()
				self.grid.finish_reflow()
			for row in range(self.grid.count()):
				if str(self.albums[self.grid.item(row).data(Qt.UserRole)].folder) == album:
					self.grid.setCurrentRow(row)
					if not matches:
						self.grid.scrollToItem(self.grid.item(row))
					break
			if matches:
				self.grid.verticalScrollBar().setValue(int(state.get('album_scroll', 0)))
		folder_signature = (self.tree.verticalScrollBar().maximum(), self.tree.verticalScrollBar().value())
		self.folder_restore_stable = self.folder_restore_stable + 1 if folder_signature == self.folder_restore_signature else 0
		self.folder_restore_signature = folder_signature
		folders_placed = not matches or self.tree.verticalScrollBar().maximum() >= int(state.get('browser_scroll', 0))
		if folders_placed and self.folder_restore_stable >= FOLDER_RESTORE_STEADY_TICKS:
			self.tree.show_folders()
		signature = (self.tree.verticalScrollBar().maximum(), self.grid.verticalScrollBar().maximum(), self.grid.count())
		self.browsing_restore_stable = self.browsing_restore_stable + 1 if signature == self.browsing_restore_signature else 0
		self.browsing_restore_signature = signature
		settled = (not matches or (self.tree.verticalScrollBar().maximum() >= int(state.get('browser_scroll', 0))
								and self.grid.verticalScrollBar().maximum() >= int(state.get('album_scroll', 0))))
		if ready and settled and self.browsing_restore_stable >= 3:
			self.cancel_browsing_restore()
			return
		if self.browsing_restore_attempts < 100:
			self.browsing_restore_timer.start(30 if ready else 100)

	def set_controls(self):
		self.play.setEnabled(bool(self.queue) and not self.cd_loading)
		self.previous.setEnabled(bool(self.queue))
		self.album_button.setEnabled(0 <= self.queue_index < len(self.queue))
		self.update_album_shortcut()
		self.next.setEnabled(self.queue_index + 1 < len(self.queue) or self.next_album() is not None)
		self.update_track_markers()
		if getattr(self, 'taskbar', None):
			self.taskbar.update()

	def update_track_markers(self):
		playing_row = -1
		if (self.viewed_album is not None and self.queue_index >= 0
				and self.player.playbackState() == QMediaPlayer.PlayingState
				and self.queue[self.queue_index][1].folder == self.viewed_album.folder):
			playing_row = self.queue_index
		for row in range(self.album_table.rowCount()):
			item = self.album_table.item(row, 0)
			if item is not None:
				item.setData(PLAYING_ROLE, row == playing_row)
				item.setData(Qt.AccessibleDescriptionRole, 'Playing' if row == playing_row else '')

	def sync_media(self, *_):
		"""Tell the system's media controls (Android's notification, Linux's MPRIS) what is playing."""
		if not self.is_android and self.desktop_media.service is None:
			return
		if not 0 <= self.queue_index < len(self.queue):
			(self.android_media if self.is_android else self.desktop_media).update(state='stopped')
			return
		track, album = self.queue[self.queue_index]
		playing = self.player.playbackState() == QMediaPlayer.PlayingState
		state = dict(state='playing' if playing else 'paused', title=track.title,
					artist=track.artist or album.artist, album=album.title,
					cover=self.android_media.cover_file(album.artwork), duration=self.player.duration())
		if self.is_android:
			self.android_media.update(**state, position=self.player.position())
			return
		volume = self.volume.value() if hasattr(self, 'volume') else 100
		can_next = self.queue_index + 1 < len(self.queue) or self.next_album() is not None
		self.desktop_media.update(**state, track=f'{track.path}#{track.cd_start}', volume=volume, can_next=can_next)

	def media_command(self, name, value):
		playing = self.player.playbackState() == QMediaPlayer.PlayingState
		if name == 'next':
			self.next_track()
		elif name == 'previous':
			self.previous_track()
		elif name == 'seek':
			self.player.setPosition(value)
			self.sync_media()
		elif name == 'volume':
			self.volume.setValue(value)
		elif name == 'raise':
			if self.isMinimized():
				self.showNormal()
			self.raise_()
			self.activateWindow()
		elif name == 'quit':
			self.close()
		elif (name == 'play' and not playing) or (name == 'pause' and playing):
			self.toggle_play()

	def toggle_play(self):
		if not self.queue or self.cd_loading:
			return
		if self.player.source().isEmpty() and self.queue[self.queue_index][0].cd_source:
			self.play_index(self.queue_index)
			return
		if self.player.playbackState() == QMediaPlayer.PlayingState:
			self.player.pause()
		else:
			if self.resume_position is not None:
				self.resume_play_requested = True
				self.apply_resume_position()
			else:
				self.player.play()

	def previous_track(self):
		if self.player.position() > 3000 or self.queue_index == 0:
			self.player.setPosition(0)
		else:
			self.play_index(self.queue_index - 1)

	def next_track(self):
		if self.queue_index + 1 < len(self.queue):
			self.play_index(self.queue_index + 1)
		else:
			album = self.next_album()
			if album is not None:
				# Opening and playing each change half of what the album button checks, so it decides once both are done.
				self.album_shortcut_held = True
				try:
					# Follow along only when the finished album's tracks were on screen; anyone looking
					# elsewhere is probably choosing what to play, so they keep their place.
					finished = self.queue[self.queue_index][1]
					watching = (self.viewed_album is not None and self.viewed_album.folder == finished.folder
								and (not self.compact_mode or self.workspace.page == 'library'))
					if watching:
						self.show_album(album)
					self.play_album(album, 0)
				finally:
					self.album_shortcut_held = False
				self.update_album_shortcut()

	def next_album(self):
		if not self.queue or not self.settings.value('continuous_playback', True, type=bool):
			return None
		current = self.queue[self.queue_index][1].folder
		ordered = [self.albums[self.grid.item(row).data(Qt.UserRole)] for row in range(self.grid.count())]
		index = next((i for i, album in enumerate(ordered) if album.folder == current), -1)
		return next((album for album in ordered[index + 1:] if album.tracks), None) if index >= 0 else None

	def media_status_changed(self, status):
		self.apply_resume_position()
		if status == QMediaPlayer.EndOfMedia:
			if not self.queue:
				return
			if self.queue_index + 1 < len(self.queue):
				self.next_track()
			elif self.next_album() is not None:
				self.next_track()
			else:
				self.finish_playback()

	def finish_playback(self):
		if not self.queue:
			return
		opacity = self.library_opacity.opacity()
		self.cd_request += 1
		self.cd_loading = False
		for worker in self.scanners:
			if isinstance(worker, DiscReader):
				worker.requestInterruption()
		self.play_tracker.finish()
		self.player.stop()
		self.player.setSource(QUrl())
		self.queue = []
		self.queue_index = -1
		self.resume_position = None
		self.resume_play_requested = False
		for key in ('track', 'album', 'position'):
			self.settings.remove('session/' + key)
		self.track_title.setText('')
		self.setWindowTitle(APP_NAME)
		self.update_now_playing_cover()
		self.show_albums(play_sound=False)
		play_case_sound('close')
		self.set_controls()
		self.theme_from_now_playing()
		duration = round(self.theme_fade_seconds() * 1000)
		if duration and opacity < 1:
			self.set_album_backdrop_opacity(opacity)
			self.view_fade = QVariantAnimation(self)
			self.view_fade.setDuration(duration)
			self.view_fade.setStartValue(opacity)
			self.view_fade.setEndValue(1.0)
			self.view_fade.valueChanged.connect(self.set_album_backdrop_opacity)
			self.view_fade.finished.connect(self.stop_view_fade)
			self.view_fade.start()

	def playback_changed(self, state):
		self.update_transport_icons()
		self.update_track_markers()
		if getattr(self, 'taskbar', None):
			self.taskbar.update()

	def position_changed(self, position):
		if not self.seek.isSliderDown():
			self.seek.setValue(position)

	def duration_changed(self, duration):
		self.seek.setRange(0, duration)
		self.seek.setEnabled(duration > 0 and self.player.isSeekable())
		self.apply_resume_position()

	def playback_error(self, error, message):
		logging.error('Playback error %s for %s: %s', error.name, self.player.source().toDisplayString(), message)
		if error == QMediaPlayer.FormatError and self.player.playbackState() == QMediaPlayer.PlayingState and self.player.position() > 0:
			# A damaged frame is skipped and playback carries on, so stay quiet unless it really stalls.
			source, position = self.player.source(), self.player.position()
			QTimer.singleShot(PLAYBACK_STALL_MS, lambda: self.report_playback_stall(source, position, message))
			return
		self.statusBar().showMessage(f'Playback error: {message}')

	def report_playback_stall(self, source, position, message):
		if (not self.closing and self.player.source() == source and self.player.position() == position
				and self.player.playbackState() == QMediaPlayer.PlayingState):
			self.statusBar().showMessage(f'Playback error: {message}')

	def shutdown_playback(self):
		self.case_loader.shutdown()
		if self.playback_shutdown:
			return
		self.playback_shutdown = True
		self.player.stop()
		self.player.setSource(QUrl())
		self.clear_playback_file()
		self.player.setAudioOutput(None)

	def closeEvent(self, event):
		self.android_media.update(state='stopped')
		self.desktop_media.update(state='stopped')
		metadata = getattr(self, 'metadata_dialog', None)
		if metadata is not None:
			if metadata.job is not None and metadata.job.isRunning():
				self.close_after_metadata = True
				metadata.close()
				event.ignore()
				return
			metadata.close()
		self.browsing_restore_timer.stop()
		self.tree.search.shutdown()
		self.album_scale_timer.stop()
		self.case_prefetch_timer.stop()
		self.theme_prepare_timer.stop()
		self.settings_prepare_timer.stop()
		self.discard_prepared_settings()
		if self.theme_preparer is not None:
			self.theme_preparer.requestInterruption()
			self.theme_preparer.wait()
		self.pending_eject = None
		if getattr(self, 'settings_dialog', None) is not None:
			self.settings_dialog.accept()
		self.stop_view_fade()
		self.disc_timer.stop()
		self.cd_request += 1
		if getattr(self, 'taskbar', None):
			self.taskbar.close()
		if not self.closing:
			save_session_palette(self.settings)
		self.clear_theme_fade()
		if not self.closing:
			self.settings.setValue('window_geometry', self.saveGeometry())
			self.settings.setValue('sidebar_width', self.workspace.sidebar_width)
			self.save_browsing_state()
			self.save_session()
		self.settings.setValue('volume', self.volume.value())
		self.play_tracker.close()
		self.recap_timer.stop()
		self.shutdown_playback()
		if self.scanners:
			self.closing = True
			for scanner in self.scanners:
				scanner.requestInterruption()
			event.ignore()
			self.hide()
		else:
			event.accept()


if __name__ == '__main__':
	from ui_scale import apply_ui_scale, restart_app
	if not {'--install-desktop-entry', '--smoke-test'} & set(sys.argv):
		# Qt reads its scale factor only while the application starts, so this must come first.
		apply_ui_scale(create_app_settings)
	app = QApplication(sys.argv)
	if running_on_android():
		# Packaged image plugins stay beside PySide6 instead of the app's native libraries.
		import PySide6
		QApplication.addLibraryPath(str(Path(PySide6.__file__).parent / 'Qt' / 'plugins' / 'imageformats'))
	from app_identity import configure_app
	configure_app(app)
	from runtime_errors import install_error_log
	install_error_log(app)
	app.setStyle('Fusion')
	app.setStyleSheet(STYLE)
	if '--install-desktop-entry' in sys.argv:
		from app_identity import install_desktop_entry
		install_desktop_entry()
		sys.exit(0)
	elif '--smoke-test' in sys.argv:
		from packaging_smoke import run_smoke
		sys.exit(run_smoke(app, PlayerWindow))
	else:
		from app_paths import FROZEN
		if FROZEN:
			from app_updates import remove_replaced_files
			remove_replaced_files()
		window = PlayerWindow()
		if not FROZEN and not running_on_android():
			from dev_screenshot import install_dev_screenshot
			install_dev_screenshot(window)
		window.show()
		QTimer.singleShot(0, window.show_first_run_setup)
		code = app.exec()
		# Restarting only now means the closing window has saved and synced every setting.
		if app.property('restartRequested'):
			restart_app()
		sys.exit(code)
