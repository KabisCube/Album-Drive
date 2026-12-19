// PlayerWindow.recap_artwork and recap_case, with year_recap's artwork_theme_colors: the case a recap page shows for
// the album or song played most, from the folder it was played from (it may not be in the grid). Its art is the
// folder's cover, else the most played track's own; without art the case gets the handwritten sleeve with the folder's
// name. Kept apart from the grid's covers, which a scan replaces whole.
#pragma once

#include <QObject>
#include <QVariantMap>

class ArtworkStore;
class SleeveStore;

class RecapAlbums : public QObject
{
	Q_OBJECT

public:
	// artworks: the recap's own cover store, which its image provider (image://recapartwork) reads.
	RecapAlbums(ArtworkStore *artworks, SleeveStore *sleeves, QObject *parent = nullptr);
	// {key (the folder: the case's scratches), trayColor, artworkUrl, colors}: colors is the page's theme
	// {background, text, highlight, accent, backgroundAccent} from the art in the "any" mode, or null without art.
	Q_INVOKABLE QVariantMap album(const QString &folder, const QString &path);

	static constexpr const char *kImageProvider = "recapartwork";

private:
	ArtworkStore *m_artworks;
	SleeveStore *m_sleeves;
};
