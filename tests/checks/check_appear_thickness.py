"""Controls the layout hides are gone at once; when they show again they pop in flat and spring up to full thickness.
Whole pages that switch do neither."""
import os

os.environ['QT_QPA_PLATFORM'] = 'offscreen'

from PySide6.QtCore import Qt
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication, QHBoxLayout, QStackedWidget, QVBoxLayout, QWidget

app = QApplication([])

from themes import ChunkyCheckBox, ThemedButton, ThemedComboBox, ThemeSlider

SETTLE_MS = 900
FIRST_FRAMES_MS = 30

window = QWidget()
layout = QVBoxLayout(window)
button = ThemedButton('Refresh')
combo = ThemedComboBox()
combo.addItems(['one', 'two'])
check = ChunkyCheckBox('Option')
slider = ThemeSlider()
slider.setOrientation(Qt.Horizontal)
row = QWidget()
row_layout = QHBoxLayout(row)
row_layout.addWidget(ThemedButton('In a row'))
pages = QStackedWidget()
first, second = QWidget(), QWidget()
page_button = ThemedButton('Page two')
QVBoxLayout(first).addWidget(ThemedButton('Page one'))
QVBoxLayout(second).addWidget(page_button)
pages.addWidget(first)
pages.addWidget(second)
for widget in (button, combo, check, slider, row, pages):
	layout.addWidget(widget)
window.resize(500, 700)
window.show()
QTest.qWait(50)


def leftovers():
	return [child for child in window.findChildren(QWidget) if child.parentWidget() is window and child not in
			(button, combo, check, slider, row, pages)]


for widget in (button, combo, check, slider, row):
	widget.hide()
	assert not leftovers(), (type(widget).__name__, leftovers())
	QTest.qWait(FIRST_FRAMES_MS)
	widget.show()
	assert widget.property('thicknessGrowth') == 0, (type(widget).__name__, widget.property('thicknessGrowth'))
	QTest.qWait(FIRST_FRAMES_MS)
	growth = widget.property('thicknessGrowth')
	assert growth is not None and 0 < growth < 1, (type(widget).__name__, growth)
	QTest.qWait(SETTLE_MS)
	assert widget.property('thicknessGrowth') is None, type(widget).__name__

pages.setCurrentIndex(1)
QTest.qWait(FIRST_FRAMES_MS)
assert page_button.property('thicknessGrowth') is None
pages.setCurrentIndex(0)
window.close()
print('PASS: hidden buttons, dropdowns, checkboxes, sliders and rows vanish at once and pop back in flat, springing up to '
	'full thickness; page switches do not')
