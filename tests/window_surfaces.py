from PySide6.QtCore import QPoint
from PySide6.QtGui import QColor

from themes import PANEL_SHADE

GAP_INSET = 2


def base_color(background):
	"""The main window's base, a shade darker than the theme background its panels use."""
	return QColor(background).darker(PANEL_SHADE).name()


def gap_color(window):
	"""The window's base as shown in the gap between the sidebar and the album area."""
	area = window.library_area
	point = area.mapTo(window, QPoint(-GAP_INSET, area.height() // 2))
	return window.grab().toImage().pixelColor(point).name()


def paper_color(colors):
	"""The track list paper for an album's colors: in the album's own background, it takes the darker base."""
	paper = colors['paperBackgroundColor']
	return base_color(paper) if QColor(paper) == QColor(colors['themeBackground']) else QColor(paper).name()
