"""The Windows title bar gets colors in Windows' byte order and stays off where Windows can't color it."""

import os
import unittest

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')

from PySide6.QtGui import QColor
from PySide6.QtWidgets import QApplication, QWidget

from windows_title_bar import WindowsTitleBars, color_ref


app = QApplication.instance() or QApplication([])


class TitleBarTests(unittest.TestCase):
	def test_color_is_blue_green_red(self):
		self.assertEqual(color_ref(QColor('#102030')), 0x302010)
		self.assertEqual(color_ref(QColor('#ff0000')), 0x0000ff)

	def test_off_without_a_native_windows_window(self):
		window = QWidget()
		title_bars = WindowsTitleBars(window)
		self.assertFalse(title_bars.enabled)
		title_bars.set_colors('#c04040', '#ffffff')
		self.assertEqual(title_bars.applied, {})
		window.deleteLater()


if __name__ == '__main__':
	unittest.main()
