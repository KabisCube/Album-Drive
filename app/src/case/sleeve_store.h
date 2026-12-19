// The plain cream sleeve of an album without art, with its title handwritten on it (main.cd_case_image's sleeve
// without a cover): the title, the artist's marker font (PlayerWindow.artist_handwriting), the ink colour (the
// marker_text_color setting) and the largest text size. Albums are remembered on the GUI thread; the image provider
// (SleeveImages) reads them on Qt Quick's image loading threads.
#pragma once

#include <QColor>
#include <QHash>
#include <QMutex>
#include <QObject>
#include <QQuickImageProvider>
#include <QVariantList>

struct HandwritingFont {
	QString id;      // the font file's path under assets/fonts/handwriting, as artist_handwriting saves it
	QString family;
	QString style;   // its first style (font_support.load_handwriting_fonts)
};

struct Sleeve {
	QString title;
	QString family;
	QString style;
	QColor ink;
	int maximumSize = 0;
};

// cd_case_image without a cover, the sleeve part: the paper over case_loader's SLEEVE_BOX, the title inked inside
// the sleeve, in the case texture's pixels from the box's top left.
QImage paintSleeve(const Sleeve &sleeve);

class SleeveStore : public QObject
{
	Q_OBJECT
	// themes.MARKER_COLOR_DEFAULT unless set: the handwriting's colour.
	Q_PROPERTY(QString ink READ ink WRITE setInk NOTIFY restyled)
	// The largest pixel size the title is tried at (handwritten_title_path's maximum), in case units.
	Q_PROPERTY(int maximumSize READ maximumSize WRITE setMaximumSize NOTIFY restyled)

public:
	explicit SleeveStore(const QList<HandwritingFont> &fonts, QObject *parent = nullptr);

	QString ink() const;
	void setInk(const QString &ink);
	int maximumSize() const;
	void setMaximumSize(int size);

	// Remembers an album without art: its title, and its artist's font (chosen and saved the first time the
	// artist is seen). GUI thread.
	void remember(const QString &key, const QString &title, const QString &albumFolder);
	// The address of the album's sleeve; revision is the album's cover revision (a tag save raises it). It changes
	// with the ink and size too, so no image cache keeps an old sleeve. GUI thread.
	QString url(const QString &key, int revision) const;
	// An address from url with the current ink and size (for cases that hold their address). GUI thread.
	Q_INVOKABLE QString restyledUrl(const QString &url) const;
	// What the provider paints for a key; thread-safe.
	Sleeve sleeve(const QString &key) const;

signals:
	void restyled();

private:
	// PlayerWindow.artist_handwriting: the artist's saved font, else one picked from the artist's digest, skipping
	// those other artists already have while any is free, and saved.
	HandwritingFont artistFont(const QString &artistFolder) const;

	QList<HandwritingFont> m_fonts;
	mutable QMutex m_mutex;
	QHash<QString, Sleeve> m_sleeves;
	QColor m_ink;
	int m_maximumSize;
	int m_styleRevision = 0;
};

// image://sleeve/<percent-encoded key>/<revision>: the sleeve as case_loader's SLEEVE_BOX of the case texture holds
// it, at the requested size.
class SleeveImages : public QQuickImageProvider
{
public:
	explicit SleeveImages(const SleeveStore *sleeves);
	QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
	const SleeveStore *m_sleeves;
};
