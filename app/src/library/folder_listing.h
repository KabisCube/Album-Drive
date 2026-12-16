// music_folders: what the in-app folder picker (MusicFolderDialog) needs from the file system — a folder's
// subfolders, the folder a typed path means, and the places its Home and Music buttons open.
#pragma once

#include <QObject>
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
	// The folder above, or the folder itself at the top of its drive (Path.parent).
	Q_INVOKABLE QString parentFolder(const QString &folder) const;
	// MusicFolderDialog.typed_path: ~ for the home folder, relative to the shown folder, tidied (os.path.normpath).
	Q_INVOKABLE QString typedPath(const QString &text, const QString &shownFolder) const;
	// choose_music_directory: where the picker starts for the current library folder.
	Q_INVOKABLE QString pickerStart(const QString &current) const;
	// The path as the picker's field and the settings show it (the system's separators).
	Q_INVOKABLE QString shownPath(const QString &path) const;
};
