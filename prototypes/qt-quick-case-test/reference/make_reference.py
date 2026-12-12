"""Draws the reference picture with Album Drive's own case code, and writes what the Qt Quick version needs.

Outputs, all into the folder given as the first argument:
  artwork.png    test sleeve art, made here so both sides use the same file
  reference.png  three cases drawn by case_shell.paint_cd_case, exactly as the app draws them
  scene.json     where each case sits, plus the per-album random data (scratches, tray colour)

The random finish comes from Python's random module seeded by a hash of the album key. Porting that is
plain arithmetic, not drawing, so this test hands the values over instead of re-deriving them in C++."""
import json
import math
import os
import sys

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
SOURCE_FOLDER = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'src')
sys.path.insert(0, os.path.abspath(SOURCE_FOLDER))

from PySide6.QtCore import QPointF, QRectF, Qt
from PySide6.QtGui import QColor, QImage, QPainter, QPixmap, QRadialGradient
from PySide6.QtWidgets import QApplication, QWidget

from case_finish import finish_for_album
from case_geometry import CASE_HEIGHT, CASE_WIDTH
from case_loader import SLEEVE_BOX, prepare_case
from case_shell import artwork_tray_color, paint_cd_case
from themes import BUILDING_GRAY

VIEW_WIDTH = 1000
VIEW_HEIGHT = 420
CASE_DRAW_WIDTH = 300
CASE_DRAW_HEIGHT = CASE_DRAW_WIDTH * CASE_HEIGHT / CASE_WIDTH
CASE_TOP = 50
HOVER_ANGLE = 2.0  # the app's default hover rotation, NUMERIC_DEFAULTS['hover_rotation']
ARTWORK_SIDE = 600
GRID_ICON_TARGET = (CASE_DRAW_WIDTH * 2, CASE_DRAW_WIDTH * 2)  # only sizes prepare_case's unused grid copy

# One case on the left half (extrudes right), one near the middle tilted like a hovered case,
# and one on the right half (extrudes left, which shows the coloured tray side).
CASES = (
	{'key': 'test-album-left', 'x': 20, 'angle': 0.0},
	{'key': 'test-album-middle', 'x': 330, 'angle': HOVER_ANGLE},
	{'key': 'test-album-right', 'x': 680, 'angle': 0.0},
)


def make_artwork(path):
	"""Mostly neutral paper with one vivid ink, so the app picks a coloured tray instead of the default."""
	image = QImage(ARTWORK_SIDE, ARTWORK_SIDE, QImage.Format_RGB32)
	image.fill(QColor('#e9e6df'))
	painter = QPainter(image)
	painter.setRenderHint(QPainter.Antialiasing)
	painter.setPen(Qt.NoPen)
	disc = QRadialGradient(QPointF(ARTWORK_SIDE * .42, ARTWORK_SIDE * .4), ARTWORK_SIDE * .3)
	disc.setColorAt(0, QColor('#e0302a'))
	disc.setColorAt(1, QColor('#b8201c'))
	painter.setBrush(disc)
	painter.drawEllipse(QPointF(ARTWORK_SIDE * .45, ARTWORK_SIDE * .45), ARTWORK_SIDE * .24, ARTWORK_SIDE * .24)
	painter.setBrush(QColor('#2b2b2b'))
	bar_height = ARTWORK_SIDE * .035
	for bar in range(4):
		painter.drawRect(QRectF(ARTWORK_SIDE * .1, ARTWORK_SIDE * (.78 + bar * .05), ARTWORK_SIDE * (.8 - bar * .15), bar_height))
	painter.end()
	if not image.save(path):
		raise SystemExit(f'could not write {path}')


def main():
	output_folder = os.path.abspath(sys.argv[1])
	os.makedirs(output_folder, exist_ok=True)
	app = QApplication([])
	app.setProperty('themeBackground', BUILDING_GRAY)

	artwork_path = os.path.join(output_folder, 'artwork.png')
	make_artwork(artwork_path)
	with open(artwork_path, 'rb') as artwork_file:
		artwork = artwork_file.read()
	prepared = prepare_case(artwork, artwork, GRID_ICON_TARGET)
	if prepared.source is None:
		raise SystemExit('prepare_case gave no pixels')
	source_width, source_height = prepared.source_size
	case_image = QImage(prepared.source, source_width, source_height, QImage.Format_RGBA8888).copy()
	case_pixmap = QPixmap.fromImage(case_image)

	# paint_cd_case works out which way a case extrudes from where it sits across its window.
	view = QWidget()
	view.resize(VIEW_WIDTH, VIEW_HEIGHT)
	picture = QImage(VIEW_WIDTH, VIEW_HEIGHT, QImage.Format_ARGB32_Premultiplied)
	picture.fill(QColor(BUILDING_GRAY))
	painter = QPainter(picture)
	scene_cases = []
	for case in CASES:
		rect = QRectF(case['x'], CASE_TOP, CASE_DRAW_WIDTH, CASE_DRAW_HEIGHT)
		paint_cd_case(painter, view, rect, case_pixmap, case['key'], case['angle'], QRectF(view.rect()))
		finish = finish_for_album(case['key'])
		scene_cases.append({
			'key': case['key'],
			'rect': [rect.x(), rect.y(), rect.width(), rect.height()],
			'angle': case['angle'],
			'scratches': [{'points': [list(point) for point in scratch.points], 'width': scratch.width,
							'alphas': list(scratch.alphas)} for scratch in finish.scratches],
		})
	painter.end()
	reference_path = os.path.join(output_folder, 'reference.png')
	if not picture.save(reference_path):
		raise SystemExit(f'could not write {reference_path}')

	tray = prepared.tray or ''
	scene = {
		'view': [VIEW_WIDTH, VIEW_HEIGHT],
		'background': BUILDING_GRAY,
		'artwork': 'artwork.png',
		'trayColor': QColor(tray).name() if tray else '',
		'artworkTrayColorCheck': artwork_tray_color(artwork) or '',
		'sleeveBox': list(SLEEVE_BOX),
		'casePixmapSize': [source_width, source_height],
		'cases': scene_cases,
	}
	with open(os.path.join(output_folder, 'scene.json'), 'w') as scene_file:
		json.dump(scene, scene_file, indent=1)
	print(f'tray colour: {scene["trayColor"] or "default"}; sleeve box {SLEEVE_BOX}; '
		f'scratches per case: {[len(case["scratches"]) for case in scene_cases]}')


if __name__ == '__main__':
	main()
