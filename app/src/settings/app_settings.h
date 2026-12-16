// The user's settings that the app keeps between runs (QSettings). So far: whether the window uses the system's
// frame instead of the app's own (window_frame.SYSTEM_FRAME_KEY; the app's frame is the default), the album size and
// sort, and the music library: its root folder (browser_root) and the folder last opened in it (folder).
#pragma once

#include <QObject>
#include <QSettings>

class AppSettings : public QObject
{
	Q_OBJECT
	Q_PROPERTY(bool systemWindowFrame READ systemWindowFrame WRITE setSystemWindowFrame NOTIFY systemWindowFrameChanged)
	// The album size slider's percentage (album_scale) and the albums' sort mode (album_sort).
	Q_PROPERTY(int albumScale READ albumScale WRITE setAlbumScale NOTIFY albumScaleChanged)
	Q_PROPERTY(QString albumSort READ albumSort WRITE setAlbumSort NOTIFY albumSortChanged)
	// PlayerWindow.saved_library: the library's root (browser_root, else the last folder, else the music folder) and
	// the folder last opened in it (folder, else the root).
	Q_PROPERTY(QString libraryRoot READ libraryRoot WRITE setLibraryRoot NOTIFY libraryRootChanged)
	Q_PROPERTY(QString lastFolder READ lastFolder WRITE setLastFolder NOTIFY lastFolderChanged)

public:
	explicit AppSettings(QObject *parent = nullptr);

	bool systemWindowFrame() const { return m_systemWindowFrame; }
	// Saved, unless overridden for this run.
	void setSystemWindowFrame(bool systemFrame);
	// For this run only (the --frame option): nothing is saved.
	void overrideSystemWindowFrame(bool systemFrame);
	int albumScale() const { return m_albumScale; }
	void setAlbumScale(int percent);
	QString albumSort() const { return m_albumSort; }
	void setAlbumSort(const QString &mode);
	QString libraryRoot() const { return m_libraryRoot; }
	// Saved, unless overridden for this run.
	void setLibraryRoot(const QString &folder);
	QString lastFolder() const { return m_lastFolder; }
	void setLastFolder(const QString &folder);
	// For this run only (the --music option): the library opens at folder, and neither it nor the folders opened in
	// it are saved.
	void overrideLibrary(const QString &folder);

signals:
	void systemWindowFrameChanged();
	void albumScaleChanged();
	void albumSortChanged();
	void libraryRootChanged();
	void lastFolderChanged();

private:
	QSettings m_store;
	bool m_systemWindowFrame = false;
	bool m_frameOverridden = false;
	int m_albumScale;
	QString m_albumSort;
	QString m_libraryRoot;
	QString m_lastFolder;
	bool m_libraryOverridden = false;
};
