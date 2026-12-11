"""Album Drive's own title bars: dialogs get a close button, main windows all three, and the system frame opts out."""

import os
import unittest

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')

from PySide6.QtCore import QPointF, Qt
from PySide6.QtWidgets import QApplication, QDialog, QMainWindow

from window_frame import FRAME_BAND, SURFACE_MAX_DEPTH, TITLE_BAR_HEIGHT, TITLE_CONTENT_OVERLAP, WindowFrames, frame_paths


app = QApplication.instance() or QApplication([])


def forced_frames(system_frame=False):
	frames = WindowFrames()
	frames.supported = True
	frames.set_system_frame(system_frame)
	return frames


class WindowFrameTests(unittest.TestCase):
	def test_off_where_the_platform_has_no_frames(self):
		window = QDialog()
		self.assertIsNone(WindowFrames().attach(window))
		self.assertFalse(window.windowFlags() & Qt.FramelessWindowHint)
		window.deleteLater()

	def test_dialog_gets_a_close_button_above_its_content(self):
		window = QDialog()
		frame = forced_frames().attach(window)
		self.assertEqual(list(frame.title_bar.buttons), ['close'])
		self.assertTrue(window.windowFlags() & Qt.FramelessWindowHint)
		self.assertEqual(window.contentsMargins().top(), TITLE_BAR_HEIGHT - TITLE_CONTENT_OVERLAP)
		window.resize(400, 300)
		window.show()
		app.processEvents()
		self.assertEqual(frame.title_bar.geometry().width(), 400)
		window.close()
		window.deleteLater()

	def test_main_window_buttons_and_title(self):
		window = QMainWindow()
		frame = forced_frames().attach(window)
		self.assertEqual(list(frame.title_bar.buttons), ['minimize', 'maximize', 'close'])
		window.setWindowTitle('Album Drive — Song')
		self.assertEqual(frame.title_bar.title.text(), 'Album Drive — Song')
		window.deleteLater()

	def test_system_frame_keeps_the_window_untouched(self):
		window = QMainWindow()
		self.assertIsNone(forced_frames(system_frame=True).attach(window))
		self.assertFalse(window.windowFlags() & Qt.FramelessWindowHint)
		self.assertEqual(window.contentsMargins().top(), 0)
		window.deleteLater()

	def test_frame_never_covers_the_content_at_any_thickness_or_roundness(self):
		width, height, logo_right, logo_bottom = 1040, 680, 301, 56
		inside, logo = QPointF(500, 300), QPointF(150, TITLE_BAR_HEIGHT + FRAME_BAND)
		edge, band_inside = QPointF(.5, 300), QPointF(FRAME_BAND - .5, 300)
		for half_steps in range(2 * SURFACE_MAX_DEPTH + 1):
			depth = half_steps / 2
			for radius in range(17):
				for title_left, beside_top in ((0, FRAME_BAND), (logo_right, logo_bottom)):
					face, body = frame_paths(width, height, TITLE_BAR_HEIGHT, title_left, beside_top, None, depth, float(radius))
					with self.subTest(depth=depth, radius=radius, title_left=title_left):
						self.assertFalse(face.contains(inside))
						self.assertFalse(body.contains(inside))
						self.assertTrue(face.contains(edge))
						self.assertTrue(face.contains(band_inside) or body.contains(band_inside))
						self.assertEqual(face.contains(logo), bool(title_left))


if __name__ == '__main__':
	unittest.main()
