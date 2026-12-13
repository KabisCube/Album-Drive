"""Makes made-up covers for tools/check_theme_colors.py that reach the branches of app_theme's colour picking real
covers rarely do: flat blocks of near-black, near-white, gray, saturated, skin-like and random colours in random
shares, some with see-through parts, some not 128 pixels a side (the size the picker shrinks covers to). Then a few
made on purpose: covers whose background has to be invented, a see-through one and an unreadable one.

Usage: make_theme_cases.py <output folder> [count]
The same count always gives the same pictures."""
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw

DEFAULT_COUNT = 3000
SEED = 20261213
SAMPLE_SIDE = 128
SIZES = (SAMPLE_SIDE, SAMPLE_SIDE, 37, 129, 200, 301)
MOST_BLOCKS = 6
SEE_THROUGH_CHANCE = .15
SEE_THROUGH_ALPHA_LIMIT = 128
NOISE_CHANCE = .2
NOISE_PIXELS = 300
CHANNEL_MAX = 255
# app_theme.invented_background runs when no colour group has a majority or dominates, and nothing looks light
# though the most common colour is light by HSL lightness (pure blue: lightness .5, yet it looks dark). Shares are
# kept under DOMINANT_SHARE (.4). Each is drawn at several shades.
INVENTED_RECIPES = (
	(((0, 0, 255), .38), ((128, 0, 255), .32), ((128, 0, 0), .30)),
	(((0, 0, 255), .36), ((0, 90, 40), .34), ((90, 0, 90), .30)),
	(((0, 0, 255), .39), ((60, 60, 60), .31), ((0, 60, 120), .30)),
)
INVENTED_SHADES = 6
SHADE_STEP = 6


def random_color(rng):
	kind = rng.choice(('random', 'near black', 'near white', 'gray', 'saturated', 'skin', 'dark saturated', 'pastel'))
	if kind == 'near black':
		level = rng.randint(0, 40)
		return tuple(min(CHANNEL_MAX, level + rng.randint(0, 12)) for _ in range(3))
	if kind == 'near white':
		level = rng.randint(215, CHANNEL_MAX)
		return tuple(max(0, level - rng.randint(0, 12)) for _ in range(3))
	if kind == 'gray':
		level = rng.randint(0, CHANNEL_MAX)
		return tuple(min(CHANNEL_MAX, max(0, level + rng.randint(-7, 7))) for _ in range(3))
	if kind == 'saturated':
		channels = [CHANNEL_MAX, rng.randint(0, CHANNEL_MAX), 0]
		rng.shuffle(channels)
		return tuple(channels)
	if kind == 'skin':
		return (rng.randint(180, CHANNEL_MAX), rng.randint(110, 200), rng.randint(80, 170))
	if kind == 'dark saturated':
		channels = [rng.randint(60, 140), rng.randint(0, 40), 0]
		rng.shuffle(channels)
		return tuple(channels)
	if kind == 'pastel':
		return tuple(rng.randint(170, CHANNEL_MAX) for _ in range(3))
	return tuple(rng.randint(0, CHANNEL_MAX) for _ in range(3))


def make_cover(rng):
	width = rng.choice(SIZES)
	height = width if rng.random() < .7 else rng.choice(SIZES)
	image = Image.new('RGBA', (width, height), random_color(rng) + (CHANNEL_MAX,))
	draw = ImageDraw.Draw(image)
	for _ in range(rng.randint(0, MOST_BLOCKS)):
		left, right = sorted(rng.randint(0, width) for _ in range(2))
		top, bottom = sorted(rng.randint(0, height) for _ in range(2))
		see_through = rng.random() < SEE_THROUGH_CHANCE
		alpha = rng.randint(0, SEE_THROUGH_ALPHA_LIMIT - 1) if see_through else CHANNEL_MAX
		draw.rectangle((left, top, right, bottom), fill=random_color(rng) + (alpha,))
	if rng.random() < NOISE_CHANCE:
		for _ in range(NOISE_PIXELS):
			image.putpixel((rng.randrange(width), rng.randrange(height)), random_color(rng) + (CHANNEL_MAX,))
	return image


def striped(recipe, darken):
	image = Image.new('RGBA', (SAMPLE_SIDE, SAMPLE_SIDE))
	draw = ImageDraw.Draw(image)
	top = 0
	for index, (color, share) in enumerate(recipe):
		bottom = SAMPLE_SIDE if index == len(recipe) - 1 else top + round(share * SAMPLE_SIDE)
		shaded = tuple(max(0, channel - darken) for channel in color)
		draw.rectangle((0, top, SAMPLE_SIDE - 1, bottom - 1), fill=shaded + (CHANNEL_MAX,))
		top = bottom
	return image


def main():
	output = Path(sys.argv[1])
	count = int(sys.argv[2]) if len(sys.argv) > 2 else DEFAULT_COUNT
	output.mkdir(parents=True, exist_ok=True)
	rng = random.Random(SEED)
	for index in range(count):
		make_cover(rng).save(output / f'cover-{index:05}.png')
	for recipe_index, recipe in enumerate(INVENTED_RECIPES):
		for shade in range(INVENTED_SHADES):
			striped(recipe, shade * SHADE_STEP).save(output / f'invented-{recipe_index}-{shade}.png')
	Image.new('RGBA', (SAMPLE_SIDE, SAMPLE_SIDE), (CHANNEL_MAX, 0, 0, 0)).save(output / 'see-through.png')
	(output / 'unreadable.png').write_bytes(b'not a picture')


if __name__ == '__main__':
	main()
