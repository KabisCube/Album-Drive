"""Prints every key of a settings.ini as PySide6 reads it, in settings_dump's format, so the two can be diffed.

Usage: compare.py <settings.ini>   (only reads the file)
"""

import sys

from PySide6.QtCore import QByteArray, QSettings

settings = QSettings(sys.argv[1], QSettings.IniFormat)
for key in sorted(settings.allKeys()):
	value = settings.value(key)
	if isinstance(value, (bytes, QByteArray)):
		kind, text = 'QByteArray', bytes(value).hex()
	elif isinstance(value, list):
		kind, text = 'QStringList', '|'.join(str(item) for item in value)
	else:
		kind, text = 'QString', str(value)
	print(f'{key}\t{kind}\t{text}')
