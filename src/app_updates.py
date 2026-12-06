"""Checks GitHub for a newer Album Drive release and installs it.

Windows and Linux builds unpack the release over their own folder, keeping settings.ini and themes,
then restart. Files in use are renamed aside first and deleted on the next start.
On Android, Qt for Python has no JNI bindings, so AppUpdates.java does the downloading over a local socket
and opens Android's installer.
"""

from contextlib import contextmanager
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import socket
import sys
import tarfile
from tempfile import TemporaryFile
import threading
import urllib.request
from zipfile import BadZipFile, ZipFile

from PySide6.QtCore import QObject, Signal

from app_identity import APP_VERSION
from app_paths import FROZEN, PROJECT_ROOT
from responsive import running_on_android

RELEASES_URL = 'https://api.github.com/repos/KabisCube/Album-Drive/releases?per_page=20'
USER_AGENT = 'Album-Drive-updater'
UPDATE_SOCKET = '\0albumdrive-updates'
REQUEST_TIMEOUT_SECONDS = 30
DOWNLOAD_CHUNK_BYTES = 1 << 16
KEPT_ON_UPDATE = {'settings.ini', 'themes'}
FRESH_SUFFIX = '.update'
REPLACED_SUFFIX = '.replaced'
REPLACED_LIST = '.replaced-files'


def version_numbers(text):
	return tuple(int(number) for number in re.findall(r'\d+', text))


def asset_name():
	if running_on_android():
		return 'AlbumDrive-android-arm64.apk'
	system = 'windows' if sys.platform == 'win32' else 'linux'
	architecture = platform.machine().lower()
	architecture = {'amd64': 'x86_64', 'aarch64': 'arm64'}.get(architecture, architecture)
	return f'AlbumDrive-{system}-{architecture}' + ('.zip' if system == 'windows' else '.tar.gz')


def can_install_updates():
	return running_on_android() or FROZEN


def newest_release(releases):
	name = asset_name()
	candidates = []
	for release in releases:
		asset = next((asset for asset in release.get('assets', ()) if asset.get('name') == name), None)
		if asset is not None and not release.get('draft'):
			candidates.append((version_numbers(release.get('tag_name', '')), asset['browser_download_url']))
	if not candidates:
		return None
	version, url = max(candidates)
	return {'version': '.'.join(map(str, version)), 'url': url, 'newer': version > version_numbers(APP_VERSION)}


@contextmanager
def android_request(command):
	connection = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
	try:
		connection.settimeout(REQUEST_TIMEOUT_SECONDS)
		connection.connect(UPDATE_SOCKET)
		connection.sendall(command.encode('utf-8') + b'\n')
		with connection.makefile('rb') as replies:
			yield replies
	finally:
		connection.close()


def reply_error(line):
	word, _, detail = line.decode('utf-8').strip().partition(' ')
	return OSError(detail if word == 'error' else 'Android did not answer.')


def open_url(url):
	request = urllib.request.Request(url, headers={'User-Agent': USER_AGENT})
	return urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT_SECONDS)


def fetch(url):
	if running_on_android():
		with android_request(f'fetch {url}') as replies:
			status = replies.readline()
			if status.strip() != b'ok':
				raise reply_error(status)
			return replies.read()
	with open_url(url) as response:
		return response.read()


def download(url, destination, report_progress):
	with open_url(url) as response:
		size = int(response.headers.get('Content-Length') or 0)
		done = 0
		shown_percent = None
		while chunk := response.read(DOWNLOAD_CHUNK_BYTES):
			destination.write(chunk)
			done += len(chunk)
			percent = done * 100 // size if size else shown_percent
			if percent != shown_percent:
				report_progress(percent)
				shown_percent = percent


def install_on_android(url, report_progress):
	with android_request(f'install {url}') as replies:
		for line in replies:
			word, _, detail = line.decode('utf-8').strip().partition(' ')
			if word == 'progress':
				report_progress(int(detail))
			elif word == 'ready':
				return
			else:
				raise reply_error(line)
	raise OSError('The download stopped.')


def archive_files(archive):
	archive.seek(0)
	if sys.platform == 'win32':
		with ZipFile(archive) as package:
			for member in package.infolist():
				if not member.is_dir():
					with package.open(member) as source:
						yield member.filename, source, None
	else:
		with tarfile.open(fileobj=archive, mode='r:gz') as package:
			for member in package.getmembers():
				if member.isfile():
					yield member.name, package.extractfile(member), member.mode


def install_archive(archive, root):
	unpacked = []
	try:
		for name, source, mode in archive_files(archive):
			parts = PurePosixPath(name).parts[1:]
			if not parts or parts[0] in KEPT_ON_UPDATE or '..' in parts:
				continue
			target = root.joinpath(*parts)
			target.parent.mkdir(parents=True, exist_ok=True)
			fresh = target.with_name(target.name + FRESH_SUFFIX)
			with open(fresh, 'wb') as output:
				shutil.copyfileobj(source, output)
			if mode is not None:
				os.chmod(fresh, mode)
			unpacked.append((fresh, target))
	except BaseException:
		for fresh, _ in unpacked:
			fresh.unlink(missing_ok=True)
		raise
	replaced = []
	for fresh, target in unpacked:
		if target.exists():
			aside = target.with_name(target.name + REPLACED_SUFFIX)
			os.replace(target, aside)
			replaced.append(str(aside))
		os.replace(fresh, target)
	with open(root / REPLACED_LIST, 'a', encoding='utf-8') as listing:
		listing.writelines(path + '\n' for path in replaced)


def remove_replaced_files(root=PROJECT_ROOT):
	listing = root / REPLACED_LIST
	if not listing.is_file():
		return
	remaining = []
	for path in listing.read_text(encoding='utf-8').splitlines():
		try:
			Path(path).unlink(missing_ok=True)
		except OSError:
			remaining.append(path + '\n')
	if remaining:
		listing.write_text(''.join(remaining), encoding='utf-8')
	else:
		listing.unlink()


class AppUpdater(QObject):
	found = Signal(object)
	failed = Signal(str)
	progress = Signal(int)
	installed = Signal()

	def check(self):
		self.run_in_background(lambda: self.found.emit(newest_release(json.loads(fetch(RELEASES_URL)))))

	def install(self, release):
		self.run_in_background(lambda: self.install_release(release['url']))

	def install_release(self, url):
		if running_on_android():
			install_on_android(url, self.progress.emit)
		else:
			with TemporaryFile() as archive:
				download(url, archive, self.progress.emit)
				install_archive(archive, PROJECT_ROOT)
		self.installed.emit()

	def run_in_background(self, work):
		def guarded():
			try:
				work()
			except (OSError, ValueError, KeyError, tarfile.TarError, BadZipFile) as error:
				try:
					self.failed.emit(str(error) or type(error).__name__)
				except RuntimeError:
					pass
			except RuntimeError:
				pass
		threading.Thread(target=guarded, daemon=True).start()
