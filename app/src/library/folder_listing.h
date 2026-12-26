// music_folders: what the in-app folder picker (MusicFolderDialog) needs from the file system — a folder's
// subfolders, the folder a typed path means, and the places its Home and Music buttons open.
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class FolderListing : public QObject
{
	Q_OBJECT
	// music_folders.home_directory and music_directory: on Android the shared storage, not the app's own folder.
	Q_PROPERTY(QString homeFolder READ homeFolder CONSTANT)
	Q_PROPERTY(QString musicFolder READ musicFolder CONSTANT)

public:
	explicit FolderListing(QObject *parent = nullptr);

	static QString homeFolder();
	static QString musicFolder();
	// MusicFolderDialog.open_directory: the folder's subfolders, hidden (dot) ones left out, sorted ignoring case;
	// readable is false when the folder cannot be listed. {readable, folders}
	Q_INVOKABLE QVariantMap subfolders(const QString &folder) const;
	Q_INVOKABLE bool isFolder(const QString &path) const;
	Q_INVOKABLE bool isFile(const QString &path) const;
	// MusicFolderDialog.open_directory with file_suffixes (the cover image picker): the folder's files with one of
	// the suffixes (lower case, with the dot), sorted like the folders: {readable, files}.
	Q_INVOKABLE QVariantMap filesWithSuffixes(const QString &folder, const QStringList &suffixes) const;
	// A file with one of the suffixes (go_to_typed_path's image check).
	Q_INVOKABLE bool isFileWithSuffix(const QString &path, const QStringList &suffixes) const;
	// choose_image_file: where the cover picker starts, the album's folder when it is there.
	Q_INVOKABLE QString imagePickerStart(const QString &folder) const;
	// The folder above, or the folder itself at the top of its drive (Path.parent).
	Q_INVOKABLE QString parentFolder(const QString &folder) const;
	// The picker's step above the drives' tops (the user's design; Python's picker stopped at a drive's top, and
	// another drive had to be typed): [{path, name}], in order. Windows: each drive letter, named by its label as
	// Explorer does ("Data (D:)"). Linux: the file system's top and what is mounted under /media, /run/media or /mnt
	// (where removable and extra drives go). Android: the shared storage and each other volume under /storage (a
	// memory card, a USB drive).
	Q_INVOKABLE QVariantList drives() const;
	// Whether the folder is one of the drives' tops: Up there goes to the drives.
	Q_INVOKABLE bool isDriveTop(const QString &folder) const;
	// MusicFolderDialog.typed_path: ~ for the home folder, relative to the shown folder, tidied (os.path.normpath).
	Q_INVOKABLE QString typedPath(const QString &text, const QString &shownFolder) const;
	// choose_music_directory: where the picker starts for the current library folder.
	Q_INVOKABLE QString pickerStart(const QString &current) const;
	// The path as the picker's field and the settings show it (the system's separators).
	Q_INVOKABLE QString shownPath(const QString &path) const;
	// PlayerWindow.open_in_file_manager: the folder in the system's file manager; on Windows, Explorer with the file
	// selected when one is given and still there. Gives "" or, when it fails, why (Python shows it on its status bar
	// as "Unable to open folder: ...").
	Q_INVOKABLE QString openInFileManager(const QString &folder, const QString &selectedFile = QString()) const;
	// FILE_MANAGER_LABEL: the menu item's name.
	Q_INVOKABLE QString fileManagerLabel() const;
	// The Python app offers no file manager on Android (show_folder_menu, show_metadata_menu).
	Q_INVOKABLE bool hasFileManager() const;
	// Whether the app may read every file: on Android 11 and later the all-files access AlbumDriveActivity asks for
	// (Environment.isExternalStorageManager); elsewhere always.
	Q_INVOKABLE bool allFilesAccess() const;
};
