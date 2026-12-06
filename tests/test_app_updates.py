import io
from pathlib import Path
import sys
import tarfile
from tempfile import TemporaryDirectory, TemporaryFile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import app_updates

ASSET = 'AlbumDrive-test.zip'


def release(tag, assets=(ASSET,), draft=False):
	return {'tag_name': tag, 'draft': draft,
			'assets': [{'name': name, 'browser_download_url': f'https://example.com/{tag}/{name}'} for name in assets]}


def packed(files):
	archive = TemporaryFile()
	if sys.platform == 'win32':
		with ZipFile(archive, 'w') as package:
			for name, data in files.items():
				package.writestr(name, data)
	else:
		with tarfile.open(fileobj=archive, mode='w:gz') as package:
			for name, data in files.items():
				entry = tarfile.TarInfo(name)
				entry.size = len(data)
				package.addfile(entry, io.BytesIO(data))
	return archive


class ReleaseChoiceTests(unittest.TestCase):
	def setUp(self):
		patcher = patch('app_updates.asset_name', return_value=ASSET)
		patcher.start()
		self.addCleanup(patcher.stop)

	def test_picks_the_highest_version_with_a_download(self):
		releases = [release('v0.2.9'), release('v0.2.10'), release('v0.3.0', assets=()), release('v0.4.0', draft=True)]
		with patch('app_updates.APP_VERSION', '0.2.9'):
			newest = app_updates.newest_release(releases)
		self.assertEqual(newest['version'], '0.2.10')
		self.assertTrue(newest['newer'])
		self.assertTrue(newest['url'].endswith('v0.2.10/' + ASSET))

	def test_same_version_is_not_newer(self):
		with patch('app_updates.APP_VERSION', '0.2.6'):
			self.assertFalse(app_updates.newest_release([release('v.0.2.6')])['newer'])

	def test_no_download_means_no_release(self):
		self.assertIsNone(app_updates.newest_release([release('v1.0.0', assets=('other.apk',))]))


class InstallTests(unittest.TestCase):
	def test_replaces_files_but_keeps_settings_and_themes(self):
		with TemporaryDirectory() as directory:
			root = Path(directory)
			(root / 'themes').mkdir()
			(root / 'themes' / 'mine.json').write_text('mine')
			(root / 'settings.ini').write_text('mine')
			(root / 'AlbumDrive.exe').write_text('old')
			files = {'AlbumDrive-x/AlbumDrive.exe': b'new', 'AlbumDrive-x/settings.ini': b'blank',
					'AlbumDrive-x/themes/mine.json': b'blank', 'AlbumDrive-x/fonts/hand.ttf': b'font',
					'AlbumDrive-x/../escape.txt': b'no'}
			with packed(files) as archive:
				app_updates.install_archive(archive, root)
			self.assertEqual((root / 'AlbumDrive.exe').read_text(), 'new')
			self.assertEqual((root / 'fonts' / 'hand.ttf').read_text(), 'font')
			self.assertEqual((root / 'settings.ini').read_text(), 'mine')
			self.assertEqual((root / 'themes' / 'mine.json').read_text(), 'mine')
			self.assertFalse((Path(directory).parent / 'escape.txt').exists())
			self.assertTrue((root / ('AlbumDrive.exe' + app_updates.REPLACED_SUFFIX)).exists())
			app_updates.remove_replaced_files(root)
			self.assertEqual(sorted(path.name for path in root.iterdir()),
							['AlbumDrive.exe', 'fonts', 'settings.ini', 'themes'])


if __name__ == '__main__':
	unittest.main()
