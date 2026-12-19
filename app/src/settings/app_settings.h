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
	// Changes whenever value() would give something new (setValue, remove): a binding that reads a setting through
	// value() reads revision too, to be evaluated again.
	Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)
	// Whether the library is the --music option's for this run (then the place in it is not saved either).
	Q_PROPERTY(bool libraryOverridden READ libraryOverridden CONSTANT)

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
	bool libraryOverridden() const { return m_libraryOverridden; }

	// Any setting by the Python app's key (the settings window's rows): the saved value, or fallback when there is
	// none. Setting or removing one emits settingChanged; the typed properties above are read once at start, so a
	// change made this way to their keys shows after a restart (as the system border does in the Python app).
	int revision() const { return m_revision; }
	Q_INVOKABLE QVariant value(const QString &key, const QVariant &fallback = QVariant()) const;
	Q_INVOKABLE bool contains(const QString &key) const;
	Q_INVOKABLE void setValue(const QString &key, const QVariant &value);
	Q_INVOKABLE void remove(const QString &key);
	// Writes the settings out now (save_on_background: the system may end the app while it is away).
	Q_INVOKABLE void sync() { m_store.sync(); }
	// The settings window's lists: the font families installed (QFontDatabase.families) and the audio outputs
	// ({label, id}: QAudioDevice.description and the device id as hex, as refresh_audio_devices stores it).
	Q_INVOKABLE QStringList fontFamilies() const;
	Q_INVOKABLE QVariantList audioOutputs() const;

signals:
	void systemWindowFrameChanged();
	void albumScaleChanged();
	void albumSortChanged();
	void libraryRootChanged();
	void lastFolderChanged();
	void settingChanged(const QString &key);
	void revisionChanged();

private:
	QSettings m_store;
	bool m_systemWindowFrame = false;
	bool m_frameOverridden = false;
	int m_albumScale;
	QString m_albumSort;
	QString m_libraryRoot;
	QString m_lastFolder;
	bool m_libraryOverridden = false;
	int m_revision = 0;
};
