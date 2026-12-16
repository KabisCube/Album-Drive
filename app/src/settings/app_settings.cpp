#include "app_settings.h"

#include "library/folder_listing.h"

#include <QDir>
#include <QStringList>

#include <algorithm>

namespace {
const QString kSystemFrameKey = QStringLiteral("system_window_frame");
constexpr bool kSystemFrameDefault = false;
// themes.NUMERIC_DEFAULTS['album_scale'] and the album size slider's range; themes.ALBUM_SORT_DEFAULT and the modes.
const QString kAlbumScaleKey = QStringLiteral("album_scale");
constexpr int kAlbumScaleDefault = 102;
constexpr int kAlbumScaleMinimum = 50;
constexpr int kAlbumScaleMaximum = 150;
const QString kAlbumSortKey = QStringLiteral("album_sort");
const QString kAlbumSortDefault = QStringLiteral("newest");
const QStringList kAlbumSortModes = {QStringLiteral("alphabetical"), QStringLiteral("oldest"), QStringLiteral("newest"),
	QStringLiteral("custom")};
// The music library (PlayerWindow.saved_library); with neither saved, music_folders.music_directory.
const QString kLibraryRootKey = QStringLiteral("browser_root");
const QString kLastFolderKey = QStringLiteral("folder");
}  // namespace

AppSettings::AppSettings(QObject *parent)
	: QObject(parent)
	, m_store(QStringLiteral("Album Drive"), QStringLiteral("Album Drive"))
	, m_systemWindowFrame(m_store.value(kSystemFrameKey, kSystemFrameDefault).toBool())
	, m_albumScale(std::clamp(m_store.value(kAlbumScaleKey, kAlbumScaleDefault).toInt(), kAlbumScaleMinimum,
		kAlbumScaleMaximum))
	, m_albumSort(m_store.value(kAlbumSortKey, kAlbumSortDefault).toString())
{
	if (!kAlbumSortModes.contains(m_albumSort))
		m_albumSort = kAlbumSortDefault;
	m_lastFolder = QDir::cleanPath(m_store.value(kLastFolderKey, FolderListing::musicFolder()).toString());
	m_libraryRoot = QDir::cleanPath(m_store.value(kLibraryRootKey, m_lastFolder).toString());
}

void AppSettings::setLibraryRoot(const QString &folder)
{
	const QString cleaned = QDir::cleanPath(folder);
	if (cleaned.isEmpty() || cleaned == m_libraryRoot)
		return;
	m_libraryRoot = cleaned;
	if (!m_libraryOverridden)
		m_store.setValue(kLibraryRootKey, cleaned);
	emit libraryRootChanged();
}

void AppSettings::setLastFolder(const QString &folder)
{
	const QString cleaned = QDir::cleanPath(folder);
	if (cleaned.isEmpty() || cleaned == m_lastFolder)
		return;
	m_lastFolder = cleaned;
	if (!m_libraryOverridden)
		m_store.setValue(kLastFolderKey, cleaned);
	emit lastFolderChanged();
}

void AppSettings::overrideLibrary(const QString &folder)
{
	m_libraryOverridden = true;
	setLibraryRoot(folder);
	setLastFolder(folder);
}

void AppSettings::setAlbumScale(int percent)
{
	percent = std::clamp(percent, kAlbumScaleMinimum, kAlbumScaleMaximum);
	if (percent == m_albumScale)
		return;
	m_albumScale = percent;
	m_store.setValue(kAlbumScaleKey, percent);
	emit albumScaleChanged();
}

void AppSettings::setAlbumSort(const QString &mode)
{
	if (mode == m_albumSort || !kAlbumSortModes.contains(mode))
		return;
	m_albumSort = mode;
	m_store.setValue(kAlbumSortKey, mode);
	emit albumSortChanged();
}

void AppSettings::setSystemWindowFrame(bool systemFrame)
{
	if (!m_frameOverridden)
		m_store.setValue(kSystemFrameKey, systemFrame);
	if (systemFrame == m_systemWindowFrame)
		return;
	m_systemWindowFrame = systemFrame;
	emit systemWindowFrameChanged();
}

void AppSettings::overrideSystemWindowFrame(bool systemFrame)
{
	m_frameOverridden = true;
	if (systemFrame == m_systemWindowFrame)
		return;
	m_systemWindowFrame = systemFrame;
	emit systemWindowFrameChanged();
}
