#include "recap_albums.h"

#include "case/sleeve_store.h"
#include "case/tray_color.h"
#include "library/album_list_model.h"
#include "library/library_scan.h"
#include "theme/artwork_theme.h"

#include <QFileInfo>
#include <QUrl>

namespace {
// The sleeve store is shared with the grid; the recap's entries get their own keys, titled by the folder's name.
const QString kSleevePrefix = QStringLiteral("recap:");
}  // namespace

RecapAlbums::RecapAlbums(ArtworkStore *artworks, SleeveStore *sleeves, QObject *parent)
	: QObject(parent)
	, m_artworks(artworks)
	, m_sleeves(sleeves)
{
}

QVariantMap RecapAlbums::album(const QString &folder, const QString &path)
{
	QByteArray artwork;
	if (QFileInfo(folder).isDir()) {
		artwork = folderArt(folder);
		if (artwork.isEmpty() && !path.isEmpty())
			artwork = trackArt(path);
	}
	QVariantMap result{{QStringLiteral("key"), folder}};
	const QColor tray = artworkTrayColor(artwork);
	result[QStringLiteral("trayColor")] = tray.isValid() ? tray.name() : QString();
	if (artwork.isEmpty()) {
		const QString sleeveKey = kSleevePrefix + folder;
		m_sleeves->remember(sleeveKey, QFileInfo(folder).fileName(), folder);
		result[QStringLiteral("artworkUrl")] = m_sleeves->url(sleeveKey, 0);
		result[QStringLiteral("colors")] = QVariant();
		return result;
	}
	m_artworks->insert(folder, artwork);
	result[QStringLiteral("artworkUrl")] = QStringLiteral("image://%1/%2/0")
		.arg(QLatin1String(kImageProvider), QString::fromLatin1(QUrl::toPercentEncoding(folder)));
	const std::optional<ThemeColors> colors = artworkThemeColors(artwork, ArtworkThemeMode::Any);
	if (!colors) {
		result[QStringLiteral("colors")] = QVariant();
		return result;
	}
	result[QStringLiteral("colors")] = QVariantMap{{QStringLiteral("background"), colors->background.name()},
		{QStringLiteral("text"), colors->text.name()}, {QStringLiteral("highlight"), colors->highlight.name()},
		{QStringLiteral("accent"), colors->accent.name()},
		{QStringLiteral("backgroundAccent"), colors->backgroundAccent.name()}};
	return result;
}
