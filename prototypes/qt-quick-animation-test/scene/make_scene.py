"""Writes the data the Qt Quick animation test needs, computed by Album Drive's own code.

Usage: make_scene.py <output folder> [--albums N] [--artworks M] [--covers drawn|photo|thumbnail] [--cover-side S]
  --albums, --artworks  how many albums, and how many different covers they share (default 60 and 12)
  --covers drawn        flat drawn art as PNG (the default, the original test)
           photo        photo-like JPEGs of S x S pixels, whose decoding costs about what real covers cost
           thumbnail    the same photos passed through the app's own library.cover_thumbnail (<= 512 px JPEG),
                        as the app's thumbnail cache stores them
Outputs:
  artwork-<n>.png or .jpg  the covers
  scene.json       per album: its key and scratches (case_finish.finish_for_album); per artwork: the tray
                   colour case_shell.artwork_tray_color picks; the case texture layout; and the colours of
                   the built-in light and dark themes, as PlayerWindow.saved_theme_colors resolves them."""
import argparse
import io
import json
import os
import random
import sys
import tempfile
from types import SimpleNamespace

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
REPO_FOLDER = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..'))
sys.path.insert(0, os.path.join(REPO_FOLDER, 'src'))

from PySide6.QtCore import QPointF, QRectF, QSettings, Qt
from PySide6.QtGui import QColor, QImage, QPainter, QRadialGradient
from PySide6.QtWidgets import QApplication
from PIL import Image, ImageDraw, ImageFilter

import main as album_drive
from case_finish import finish_for_album
from case_loader import SLEEVE_BOX
from case_geometry import CASE_PIXMAP_SIZE
from case_shell import artwork_tray_color
from library import cover_thumbnail

ALBUM_COUNT = 60
ARTWORK_COUNT = 12
ARTWORK_SIDE = 600
PHOTO_SIDE = 1000           # default photo cover size, in pixels
PHOTO_QUALITY = 90          # JPEG quality of the photo covers
PHOTO_NOISE_SIGMA = 40      # grain, so the JPEG holds detail like a photo rather than flat colour
PHOTO_BLUR_RADIUS = 1.2
PHOTO_SHAPES = 12           # soft shapes per cover
SEED = 20261211
FULL_HUE_TURN = 360
THEME_IDS = {'dark': 'album-drive-default-dark', 'light': 'album-drive-default-light'}
THEME_PROPERTIES = ('themeBackground', 'themeAccent', 'themeHighlight', 'themeBackgroundAccent', 'textColor')


def make_artwork(path, hue):
	"""Neutral paper with one vivid ink, like the case test's art, in a different hue per file."""
	image = QImage(ARTWORK_SIDE, ARTWORK_SIDE, QImage.Format_RGB32)
	image.fill(QColor('#e9e6df'))
	painter = QPainter(image)
	painter.setRenderHint(QPainter.Antialiasing)
	painter.setPen(Qt.NoPen)
	disc = QRadialGradient(QPointF(ARTWORK_SIDE * .42, ARTWORK_SIDE * .4), ARTWORK_SIDE * .3)
	disc.setColorAt(0, QColor.fromHsv(hue, 210, 225))
	disc.setColorAt(1, QColor.fromHsv(hue, 220, 185))
	painter.setBrush(disc)
	painter.drawEllipse(QPointF(ARTWORK_SIDE * .45, ARTWORK_SIDE * .45), ARTWORK_SIDE * .24, ARTWORK_SIDE * .24)
	painter.setBrush(QColor('#2b2b2b'))
	for bar in range(4):
		painter.drawRect(QRectF(ARTWORK_SIDE * .1, ARTWORK_SIDE * (.78 + bar * .05), ARTWORK_SIDE * (.8 - bar * .15), ARTWORK_SIDE * .035))
	painter.end()
	if not image.save(path):
		raise SystemExit(f'could not write {path}')


def make_photo(side, index):
	"""A photo-like cover: soft coloured shapes over a gradient, with grain, as a JPEG's bytes."""
	chooser = random.Random(SEED + index)
	image = Image.linear_gradient('L').resize((side, side)).convert('RGB')
	tint = Image.new('RGB', (side, side), tuple(chooser.randrange(256) for _ in range(3)))
	image = Image.blend(image, tint, 0.6)
	draw = ImageDraw.Draw(image)
	for _ in range(PHOTO_SHAPES):
		x, y = chooser.randrange(side), chooser.randrange(side)
		radius = chooser.randrange(side // 20, side // 4)
		draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=tuple(chooser.randrange(256) for _ in range(3)))
	grain = Image.effect_noise((side, side), PHOTO_NOISE_SIGMA).convert('RGB')
	image = Image.blend(image, grain, 0.25).filter(ImageFilter.GaussianBlur(PHOTO_BLUR_RADIUS))
	output = io.BytesIO()
	image.save(output, format='JPEG', quality=PHOTO_QUALITY)
	return output.getvalue()


def theme_colors(theme_id):
	settings_file = tempfile.NamedTemporaryFile(suffix='.ini', delete=False)
	settings_file.close()
	settings = QSettings(settings_file.name, QSettings.IniFormat)
	settings.setValue('selected_color_theme', theme_id)
	colors = album_drive.PlayerWindow.saved_theme_colors(SimpleNamespace(settings=settings))
	os.unlink(settings_file.name)
	return {name: colors[name] for name in THEME_PROPERTIES}


def main():
	parser = argparse.ArgumentParser()
	parser.add_argument('output_folder')
	parser.add_argument('--albums', type=int, default=ALBUM_COUNT)
	parser.add_argument('--artworks', type=int, default=ARTWORK_COUNT)
	parser.add_argument('--covers', choices=('drawn', 'photo', 'thumbnail'), default='drawn')
	parser.add_argument('--cover-side', type=int, default=PHOTO_SIDE)
	options = parser.parse_args()
	output_folder = os.path.abspath(options.output_folder)
	os.makedirs(output_folder, exist_ok=True)
	QApplication([])
	artworks = []
	for index in range(options.artworks):
		if options.covers == 'drawn':
			name = f'artwork-{index}.png'
			path = os.path.join(output_folder, name)
			make_artwork(path, index * FULL_HUE_TURN // options.artworks)
			with open(path, 'rb') as artwork_file:
				data = artwork_file.read()
		else:
			data = make_photo(options.cover_side, index)
			if options.covers == 'thumbnail':
				data = cover_thumbnail(data)
			name = f'artwork-{index}.jpg'
			with open(os.path.join(output_folder, name), 'wb') as artwork_file:
				artwork_file.write(data)
		tray = artwork_tray_color(data)
		artworks.append({'file': name, 'trayColor': QColor(tray).name() if tray else ''})
	albums = []
	for index in range(options.albums):
		key = f'animation-test-album-{index}'
		albums.append({'key': key, 'artwork': index % options.artworks,
					'scratches': [{'points': [list(point) for point in scratch.points], 'width': scratch.width,
									'alphas': list(scratch.alphas)} for scratch in finish_for_album(key).scratches]})
	scene = {
		'albums': albums,
		'artworks': artworks,
		'sleeveBox': list(SLEEVE_BOX),
		'casePixmapSize': [CASE_PIXMAP_SIZE.width(), CASE_PIXMAP_SIZE.height()],
		'themes': {name: theme_colors(theme_id) for name, theme_id in THEME_IDS.items()},
	}
	with open(os.path.join(output_folder, 'scene.json'), 'w') as scene_file:
		json.dump(scene, scene_file, indent=1)
	print('themes:', scene['themes'])
	print(f'{len(albums)} albums, {len(artworks)} covers ({options.covers})')


if __name__ == '__main__':
	main()
