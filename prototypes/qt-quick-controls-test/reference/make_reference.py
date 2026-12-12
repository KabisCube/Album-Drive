"""Draws raised controls with Album Drive's own widgets, and writes what the Qt Quick version needs.

Usage: make_reference.py <output folder> [--icons]
  --icons  instead of the text controls, draw a panel and base row of icon buttons with every icon
           transport_icon paints (main.py), coloured the way update_transport_icons colours them

Outputs, into the output folder:
  reference.png  a raised panel with three buttons on it, plus a pressed button, a highlighted button and a
                 seek knob on the window's base, all painted by the app's own classes and functions
  scene.json     where each control sits, its text and state, and the theme values it was drawn with
  font.ttf       a copy of the app's button font, so both sides shape the same glyphs

The theme is a fresh install's: PlayerWindow.saved_theme_colors with empty settings, then the same
derived properties set_theme and refresh_theme_colors set."""
import json
import os
import shutil
import sys
import tempfile
from types import SimpleNamespace

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
REPO_FOLDER = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..'))
sys.path.insert(0, os.path.join(REPO_FOLDER, 'src'))

from PySide6.QtCore import QRect, QRectF, QSettings, QSize, Qt
from PySide6.QtGui import QColor, QFontDatabase, QImage, QPainter
from PySide6.QtWidgets import QApplication, QWidget

import main as album_drive
from font_support import configure_font_rendering, font_families
from themes import (BUILDING_GRAY, COLOR_SETTINGS, MERGED_COLOR_SETTINGS, NUMERIC_DEFAULTS, PANEL_SHADE, UI_FONT_DEFAULT,
	ThemedButton, accent_knob, button_text_font, paint_raised_surface, surface_depth)

VIEW_WIDTH = 1000
VIEW_HEIGHT = 420
PANEL_RECT = QRect(20, 20, 960, 190)
PANEL_BUTTON_TOP = 70
BASE_ROW_TOP = 260
KNOB_SIZE = QSize(60, 48)  # the knob's widget box; KnobIcon fits its face inside it
FONT_PATH = os.path.join(REPO_FOLDER, 'assets', 'fonts', UI_FONT_DEFAULT)

# On the panel: buttons on the left, middle and right, so their bodies extrude right, straight down and left.
PANEL_BUTTONS = (('Play', 60), ('Settings', 430), ('Shuffle', 790))
# On the base: a held-down button and a highlighted one, then the knob.
BASE_BUTTONS = (('Pressed', 70, {'pressed': True}), ('Highlight', 420, {'highlighted': True}))
KNOB_LEFT = 820
# The icon scene: transport icons on the panel (play highlighted, like a themeRole 'highlight' button),
# the other icons transport_icon draws on the base. Spread across the window so bodies extrude both ways.
PANEL_ICONS = (('play', 40, True), ('pause', 200, False), ('previous', 360, False), ('next', 520, False),
				('album', 680, False), ('settings', 840, False))
BASE_ICONS = (('search', 90, False), ('collapse', 270, False), ('clear', 450, False), ('eject', 630, False),
			('back', 810, False))


class RaisedPanel(QWidget):
	"""Paints like the app's header panels (main.py), whose paintEvent calls paint_raised_surface."""

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.setRenderHint(QPainter.Antialiasing)
		color = QColor(QApplication.instance().property('themeBackground') or BUILDING_GRAY)
		paint_raised_surface(painter, self, QRectF(self.rect()), color)
		painter.end()


class Knob(QWidget):
	"""Paints the seek slider's knob icon the way the slider style draws it: QIcon.paint into its box."""

	def __init__(self, accent, parent=None):
		super().__init__(parent)
		self.icon = accent_knob(accent)

	def paintEvent(self, event):
		painter = QPainter(self)
		self.icon.paint(painter, self.rect())
		painter.end()


class Base(QWidget):
	"""The main window's base under its raised panels: the background a shade darker."""

	def paintEvent(self, event):
		painter = QPainter(self)
		painter.fillRect(self.rect(), QColor(QApplication.instance().property('themeBackground')).darker(PANEL_SHADE))
		painter.end()


def apply_fresh_theme(app):
	settings_file = tempfile.NamedTemporaryFile(suffix='.ini', delete=False)
	settings_file.close()
	settings = QSettings(settings_file.name, QSettings.IniFormat)
	colors = album_drive.PlayerWindow.saved_theme_colors(SimpleNamespace(settings=settings))
	os.unlink(settings_file.name)
	app.setProperty('playerTheme', 'chunky')
	for prop, color in colors.items():
		app.setProperty(prop, color)
	# set_theme: merged colour settings, then roundness and the numeric settings at their defaults.
	properties = {key: prop for _, _, key, prop, _ in COLOR_SETTINGS}
	for alias, canonical in MERGED_COLOR_SETTINGS.items():
		app.setProperty(properties[alias], app.property(properties[canonical]))
	app.setProperty('cornerRoundness', NUMERIC_DEFAULTS['corner_roundness'])
	app.setProperty('uiThickness', NUMERIC_DEFAULTS['ui_thickness'])
	app.setProperty('buttonSize', NUMERIC_DEFAULTS['button_size'])
	app.setProperty('buttonFontSize', NUMERIC_DEFAULTS['button_font_size'])
	app.setProperty('buttonIconSize', NUMERIC_DEFAULTS['button_icon_size'])
	# refresh_theme_colors
	app.setProperty('brandTextColor', app.property('themeHighlight'))
	for prop in ('buttonTextColor', 'buttonIconColor', 'disabledTextColor'):
		app.setProperty(prop, app.property('themeBackgroundAccent'))
	return colors


def apply_ui_font(app):
	"""set_theme's font steps for the default UI font."""
	font_id = QFontDatabase.addApplicationFont(FONT_PATH)
	if font_id < 0:
		raise SystemExit(f'could not load {FONT_PATH}')
	family = QFontDatabase.applicationFontFamilies(font_id)[0]
	interface_font = QFontDatabase.font(family, 'Bold', 10)
	interface_font.setFamilies(font_families(family))
	configure_font_rendering(interface_font)
	app.setFont(interface_font)
	return family


def main():
	output_folder = os.path.abspath(sys.argv[1])
	os.makedirs(output_folder, exist_ok=True)
	app = QApplication([])
	colors = apply_fresh_theme(app)
	family = apply_ui_font(app)

	window = Base()
	window.resize(VIEW_WIDTH, VIEW_HEIGHT)
	panel = RaisedPanel(window)
	panel.setGeometry(PANEL_RECT)
	icons_scene = '--icons' in sys.argv[2:]
	buttons = []
	if icons_scene:
		icon_size = round(app.property('buttonIconSize'))
		for row, top in ((PANEL_ICONS, PANEL_BUTTON_TOP), (BASE_ICONS, BASE_ROW_TOP)):
			for name, left, highlighted in row:
				button = ThemedButton('', window)
				# update_transport_icons: highlighted buttons' icons take themeAccent, others themeBackgroundAccent.
				color = (app.property('themeAccent') if highlighted else app.property('themeBackgroundAccent')) or '#cfe10e'
				button.setIcon(album_drive.transport_icon(name, color, color))
				button.setIconSize(QSize(icon_size, icon_size))
				buttons.append((button, left, top, {'highlighted': highlighted, 'icon': name, 'iconColor': color,
													'iconSize': icon_size}))
	else:
		for text_label, left in PANEL_BUTTONS:
			buttons.append((ThemedButton(text_label, window), left, PANEL_BUTTON_TOP, {}))
		for text_label, left, state in BASE_BUTTONS:
			buttons.append((ThemedButton(text_label, window), left, BASE_ROW_TOP, state))
	for button, left, top, state in buttons:
		if state.get('highlighted'):
			button.setProperty('themeRole', 'highlight')
		button.setGeometry(QRect(left, top, button.sizeHint().width(), button.sizeHint().height()))
		if state.get('pressed'):
			button.setDown(True)
	knob = None
	if not icons_scene:
		knob = Knob(colors['themeAccent'], window)
		knob.setGeometry(QRect(KNOB_LEFT, BASE_ROW_TOP + (buttons[-1][0].height() - KNOB_SIZE.height()) // 2,
							KNOB_SIZE.width(), KNOB_SIZE.height()))
	window.show()
	for _ in range(3):  # let the button text sizing timer settle on its final pixel size
		app.processEvents()
	widgets = [panel, *(row[0] for row in buttons)] + ([knob] if knob is not None else [])
	growing = [widget for widget in widgets if widget.property('thicknessGrowth') is not None]
	if growing:
		raise SystemExit(f'{len(growing)} widgets are still growing their thickness; the picture would be mid-animation')

	picture = QImage(VIEW_WIDTH, VIEW_HEIGHT, QImage.Format_ARGB32_Premultiplied)
	picture.fill(Qt.transparent)
	window.render(picture)
	reference_path = os.path.join(output_folder, 'reference.png')
	if not picture.save(reference_path):
		raise SystemExit(f'could not write {reference_path}')
	shutil.copyfile(FONT_PATH, os.path.join(output_folder, 'font.ttf'))

	controls = [{'type': 'panel', 'rect': [PANEL_RECT.x(), PANEL_RECT.y(), PANEL_RECT.width(), PANEL_RECT.height()],
				'depth': surface_depth()}]
	for button, _, _, state in buttons:
		geometry = button.geometry()
		control = {'type': 'button', 'text': button.text(),
				'rect': [geometry.x(), geometry.y(), geometry.width(), geometry.height()],
				'pressed': bool(state.get('pressed')), 'highlighted': bool(state.get('highlighted')),
				'fontPixelSize': button_text_font(button).pixelSize()}
		if 'icon' in state:
			control.update(icon=state['icon'], iconColor=state['iconColor'], iconSize=state['iconSize'])
		controls.append(control)
	if knob is not None:
		geometry = knob.geometry()
		controls.append({'type': 'knob', 'rect': [geometry.x(), geometry.y(), geometry.width(), geometry.height()],
						'accent': colors['themeAccent']})
	app_properties = ('themeBackground', 'themeAccent', 'themeHighlight', 'buttonTextColor', 'cornerRoundness', 'uiThickness')
	scene = {
		'view': [VIEW_WIDTH, VIEW_HEIGHT],
		'theme': {name: app.property(name) for name in app_properties},
		'baseShade': PANEL_SHADE,
		'font': 'font.ttf',
		'fontFamily': family,
		'controls': controls,
	}
	with open(os.path.join(output_folder, 'scene.json'), 'w') as scene_file:
		json.dump(scene, scene_file, indent=1)
	print('theme:', scene['theme'])
	print('controls:', [(control['type'], control.get('text', ''), control['rect']) for control in controls])
	print('button font pixel sizes:', sorted({control['fontPixelSize'] for control in controls if control['type'] == 'button'}))


if __name__ == '__main__':
	main()
