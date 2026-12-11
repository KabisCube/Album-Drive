"""Colors the Windows title bars of all app windows to match the app theme.

Windows 11 takes any caption, text and border color, so the frames can follow theme fades.
Windows 10 only offers a light or dark title bar.
"""

import ctypes as ct
from ctypes import wintypes as wt
import sys

from PySide6.QtCore import QObject, Qt
from PySide6.QtGui import QColor
from PySide6.QtWidgets import QApplication

DARK_MODE_ATTRIBUTE = 20
OLD_DARK_MODE_ATTRIBUTE = 19
BORDER_COLOR_ATTRIBUTE = 34
CAPTION_COLOR_ATTRIBUTE = 35
TEXT_COLOR_ATTRIBUTE = 36
FIRST_DARK_MODE_BUILD = 17763
FIRST_NEW_DARK_MODE_BUILD = 18985
FIRST_CUSTOM_COLOR_BUILD = 22000
DARK_BACKGROUND_LIGHTNESS = .5
FRAMED_WINDOW_TYPES = (Qt.Window, Qt.Dialog)


def windows_build():
	return sys.getwindowsversion().build if sys.platform == 'win32' else 0


def color_ref(color):
	return color.red() | color.green() << 8 | color.blue() << 16


def set_window_attribute(window_id, attribute, value):
	value = ct.c_int(value)
	ct.windll.dwmapi.DwmSetWindowAttribute(wt.HWND(window_id), attribute, ct.byref(value), ct.sizeof(value))


class WindowsTitleBars(QObject):
	def __init__(self, owner):
		super().__init__(owner)
		self.app = QApplication.instance()
		self.build = windows_build()
		self.enabled = self.build >= FIRST_DARK_MODE_BUILD and QApplication.platformName() == 'windows'
		self.colors = None
		self.applied = {}
		if self.enabled:
			self.app.focusWindowChanged.connect(self.apply_all)

	def set_colors(self, background, text):
		if not self.enabled:
			return
		self.colors = (QColor(background), QColor(text))
		self.apply_all()

	def framed_windows(self):
		return [widget for widget in self.app.topLevelWidgets()
				if widget.windowType() in FRAMED_WINDOW_TYPES and widget.isVisible() and widget.windowHandle() is not None]

	def apply_all(self, *args):
		if self.colors is None:
			return
		for window in self.framed_windows():
			self.apply(int(window.winId()))

	def apply(self, window_id):
		background, text = self.colors
		colors = (background.rgb(), text.rgb())
		if self.applied.get(window_id) == colors:
			return
		self.applied[window_id] = colors
		if self.build >= FIRST_CUSTOM_COLOR_BUILD:
			set_window_attribute(window_id, CAPTION_COLOR_ATTRIBUTE, color_ref(background))
			set_window_attribute(window_id, BORDER_COLOR_ATTRIBUTE, color_ref(background))
			set_window_attribute(window_id, TEXT_COLOR_ATTRIBUTE, color_ref(text))
		else:
			dark = background.lightnessF() < DARK_BACKGROUND_LIGHTNESS
			attribute = DARK_MODE_ATTRIBUTE if self.build >= FIRST_NEW_DARK_MODE_BUILD else OLD_DARK_MODE_ATTRIBUTE
			set_window_attribute(window_id, attribute, int(dark))
