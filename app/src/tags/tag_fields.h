#pragma once
// Album Drive's tag handling (src/metadata.py and the tag reading in src/library.py), ported to TagLib.
// The point is to check that C++ with TagLib reads and writes exactly what the app's mutagen code does,
// so each function names the Python function it follows.

#include <QByteArray>
#include <QDateTime>
#include <QVector>
#include <QJsonObject>
#include <QMap>
#include <QString>

// metadata.tag_family: which tag layout a file uses. Raw ADTS .aac has no writable tags in the app.
enum class TagFamily { None, Id3, Mp4, Vorbis, Asf };
QString familyName(TagFamily family);

// metadata.FIELDS: the editor's field ids, in the editor's order.
QStringList fieldIds();

struct TagReport {
	bool opened = false;          // TagLib recognised and opened the file
	TagFamily family = TagFamily::None;
	QString fileType;             // the TagLib class that opened it, for the report
	QMap<QString, QString> fields; // metadata.read_field for every field id
	QByteArray artwork;           // library.embedded_art: the first readable embedded image
	QJsonObject library;          // library._read_track: what the library scan keeps
	bool hasId3v1 = false;        // MPEG only: TagLib must not add an ID3v1 tag the app would not write
	bool hasRiffInfo = false;     // WAV only: the RIFF INFO chunk, which the app neither reads nor removes
};

// Reads everything the app reads from one file.
TagReport readTags(const QString &path);

// metadata.write_metadata for one file: sets every given field like set_field (an empty value deletes it),
// then, when artwork is given, replaces the front cover like replace_artwork (empty bytes remove covers).
// dropped, when given, receives what the save left out (see PropertyReport::droppedOnSave).
// Returns an empty string on success, otherwise the reason.
QString writeTags(const QString &path, const QMap<QString, QString> &fields, const QByteArray *artwork,
	QStringList *dropped = nullptr);

// The "All tags" tab, as the rewrite would do it: TagLib's generic PropertyMap (NAME -> values) of the tag the app
// reads for the file's family (ID3v2 for MP3, WAV and AIFF; the Xiph comment; MP4; ASF), never the file-level union,
// which would also touch ID3v1, APE or WAV INFO. Tags the map cannot hold are only named (unsupportedData).
struct PropertyReport {
	bool opened = false;
	QMap<QString, QStringList> properties;
	QStringList unsupported;
	// What a save would leave out of the file, as "ID: value", so the user can be told exactly what is lost.
	QStringList droppedOnSave;
};
PropertyReport readProperties(const QString &path);

// Applies the editor's changes on top of the current map: a key with values replaces that key, a key with an empty
// list removes it, keys not named are passed back unchanged. Then removes the named unsupported items and saves.
// rejected receives what setProperties could not store, dropped what the save left out. Returns an empty string on success, otherwise the reason.
QString writeProperties(const QString &path, const QMap<QString, QStringList> &changes, const QStringList &removeUnsupported,
	QStringList *rejected, QStringList *dropped);

// metadata.file_stamp: what tells whether a file changed (size, modification and status change times).
struct FileStamp {
	qint64 size = -1;
	QDateTime modified;
	QDateTime changed;
	bool operator==(const FileStamp &other) const
	{
		return size == other.size && modified == other.modified && changed == other.changed;
	}
	bool operator!=(const FileStamp &other) const { return !(*this == other); }
};
FileStamp fileStamp(const QString &path);

// metadata.MetadataDocument: one file as the metadata editor shows it. The All tags tab is the PropertyReport's.
struct MetadataDocument {
	QString path;
	TagFamily family = TagFamily::None;
	QMap<QString, QString> fields;
	QMap<QString, QStringList> properties;
	QStringList unsupported;
	QStringList droppedOnSave;
	QByteArray artwork;
	FileStamp stamp;
	bool writable = false;
	QString reason;  // why it is not writable
};
// metadata.read_document; error receives why the file could not be read (or changed while it was being read).
MetadataDocument readDocument(const QString &path, QString *error);

// The editor's changes: the fields the user edited, the All tags changes (as writeProperties takes them) and, when
// replaceArtwork is set, the new front cover's bytes (empty: remove every embedded picture).
struct MetadataChanges {
	QMap<QString, QString> fields;
	QMap<QString, QStringList> properties;
	QStringList removeUnsupported;
	bool replaceArtwork = false;
	QByteArray artwork;
};
// metadata.write_metadata: changes every file in memory first and returns the reason if any of them cannot take the
// changes (then nothing is written); otherwise saves each, the saved paths into saved and failed saves into errors.
QString writeDocuments(const QVector<MetadataDocument> &documents, const MetadataChanges &changes, QStringList *saved,
	QStringList *errors);

// library.release_date: the first plausible date in a tag value or folder name as YYYY-MM-DD, or empty.
QString libraryReleaseDate(const QString &value);
