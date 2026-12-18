#include "case/artwork_image.h"
#include "tag_fields.h"

#include <QDate>
#include <QFile>
#include <QTimeZone>
#include <QFileInfo>
#include <QImage>
#include <QJsonArray>
#include <QRegularExpression>

#include <taglib/aifffile.h>
#include <taglib/asffile.h>
#include <taglib/attachedpictureframe.h>
#include <taglib/commentsframe.h>
#include <taglib/fileref.h>
#include <taglib/flacfile.h>
#include <taglib/flacpicture.h>
#include <taglib/id3v1genres.h>
#include <taglib/id3v2framefactory.h>
#include <taglib/id3v2tag.h>
#include <taglib/tbytevectorlist.h>
#include <taglib/tpropertymap.h>
#include <taglib/tfilestream.h>
#include <taglib/mp4file.h>
#include <taglib/mpegfile.h>
#include <taglib/opusfile.h>
#include <taglib/privateframe.h>
#include <taglib/textidentificationframe.h>
#include <taglib/unknownframe.h>
#include <taglib/unsynchronizedlyricsframe.h>
#include <taglib/vorbisfile.h>
#include <taglib/wavfile.h>
#include <taglib/xiphcomment.h>

#include <algorithm>
#include <memory>
#include <optional>
#include <vector>

namespace {
// library.MAX_ART_BYTES
constexpr qsizetype kMaxArtBytes = 20 * 1024 * 1024;
// mp4 track and disc numbers are 16-bit (metadata.set_field's range check)
constexpr int kMaxMp4Number = 65535;
// FLAC picture colour depth, as metadata.replace_artwork sets it from Pillow's image mode
constexpr int kDepthWithAlpha = 32;
constexpr int kDepthWithoutAlpha = 24;
const QString kFrontCoverDescription = QStringLiteral("Front cover");
const char *const kDefaultCommentLanguage = "eng";

// metadata.FIELDS: id, then the key in each family (id3, mp4, vorbis, asf). "\251" is the byte 0xA9 (©)
// of iTunes atom names; the MP4 keys are Latin-1.
struct FieldKeys {
	const char *id;
	const char *id3;
	const char *mp4;
	const char *vorbis;
	const char *asf;
};
constexpr FieldKeys kFields[] = {
	{"title", "TIT2", "\251nam", "title", "Title"},
	{"artist", "TPE1", "\251ART", "artist", "Author"},
	{"albumartist", "TPE2", "aART", "albumartist", "WM/AlbumArtist"},
	{"album", "TALB", "\251alb", "album", "WM/AlbumTitle"},
	{"date", "TDRC", "\251day", "date", "WM/Year"},
	{"originaldate", "TDOR", "----:com.apple.iTunes:ORIGINALDATE", "originaldate", "WM/OriginalReleaseTime"},
	{"tracknumber", "TRCK", "trkn", "tracknumber", "WM/TrackNumber"},
	{"discnumber", "TPOS", "disk", "discnumber", "WM/PartOfSet"},
	{"genre", "TCON", "\251gen", "genre", "WM/Genre"},
	{"composer", "TCOM", "\251wrt", "composer", "WM/Composer"},
	{"conductor", "TPE3", "----:com.apple.iTunes:CONDUCTOR", "conductor", "WM/Conductor"},
	{"lyricist", "TEXT", "----:com.apple.iTunes:LYRICIST", "lyricist", "WM/Writer"},
	{"grouping", "TIT1", "\251grp", "grouping", "WM/ContentGroupDescription"},
	{"bpm", "TBPM", "tmpo", "bpm", "WM/BeatsPerMinute"},
	{"isrc", "TSRC", "----:com.apple.iTunes:ISRC", "isrc", "WM/ISRC"},
	{"copyright", "TCOP", "cprt", "copyright", "Copyright"},
	{"publisher", "TPUB", "----:com.apple.iTunes:LABEL", "label", "WM/Publisher"},
	{"comment", "COMM", "\251cmt", "comment", "Description"},
	{"lyrics", "USLT", "\251lyr", "lyrics", "WM/Lyrics"},
};

const FieldKeys *fieldKeys(const QString &id)
{
	for (const FieldKeys &keys : kFields)
		if (id == QLatin1String(keys.id))
			return &keys;
	return nullptr;
}

TagLib::String toTag(const QString &text) { return TagLib::String(text.toStdString(), TagLib::String::UTF8); }
QString fromTag(const TagLib::String &text) { return QString::fromStdString(text.to8Bit(true)); }
TagLib::String latin1Key(const char *key) { return TagLib::String(key, TagLib::String::Latin1); }
TagLib::ByteVector toBytes(const QByteArray &data) { return TagLib::ByteVector(data.constData(), static_cast<unsigned int>(data.size())); }
QByteArray fromBytes(const TagLib::ByteVector &data) { return QByteArray(data.data(), data.size()); }

QString joinLines(const TagLib::StringList &values)
{
	QStringList lines;
	for (const TagLib::String &value : values)
		lines.append(fromTag(value));
	return lines.join(QLatin1Char('\n'));
}

// Python's str.splitlines(), which set_field uses to turn editor text into tag values.
bool isLineBoundary(QChar character)
{
	switch (character.unicode()) {
	case 0x000A: case 0x000B: case 0x000C: case 0x000D: case 0x001C: case 0x001D: case 0x001E:
	case 0x0085: case 0x2028: case 0x2029:
		return true;
	default:
		return false;
	}
}

QStringList splitLines(const QString &text)
{
	QStringList lines;
	QString current;
	for (qsizetype index = 0; index < text.size(); ++index) {
		const QChar character = text.at(index);
		if (!isLineBoundary(character)) {
			current.append(character);
			continue;
		}
		lines.append(current);
		current.clear();
		if (character == QLatin1Char('\r') && index + 1 < text.size() && text.at(index + 1) == QLatin1Char('\n'))
			++index;
	}
	if (!current.isEmpty())
		lines.append(current);
	return lines;
}

TagLib::StringList toTagList(const QStringList &lines)
{
	TagLib::StringList values;
	for (const QString &line : lines)
		values.append(toTag(line));
	return values;
}

// ---- The file and its tag ----

constexpr int kId3v1GenreCodes = 256; // a one-byte genre number; 255 means none
constexpr int kNoId3v1Genre = 255;

// Genres as the app shows them, following mutagen's TCON.genres (update_to_v24): numbers and "(n)" prefixes
// become names, RX and CR become Remix and Cover. The names are TagLib's ID3v1 list (decided 2026-12-12; it
// names 11 of the 192 entries differently from mutagen, for example 133: "Afro-Punk" against "Worldbeat"). A
// number with no name is kept as the number, where mutagen would show and save "Unknown", so no data is lost.
TagLib::StringList appGenres(const TagLib::StringList &values)
{
	const auto genreName = [](int index) {
		const TagLib::String name = TagLib::ID3v1::genre(index);
		return name.isEmpty() ? TagLib::String::number(index) : name;
	};
	static const QRegularExpression allDigits(QStringLiteral("^[0-9]+$"));
	static const QRegularExpression genrePattern(QStringLiteral("^((?:\\((?:[0-9]+|RX|CR)\\))*)(.+)?"));
	TagLib::StringList genres;
	for (const TagLib::String &rawValue : values) {
		const QString value = fromTag(rawValue);
		if (allDigits.match(value).hasMatch() && value.toInt() < kId3v1GenreCodes) {
			genres.append(genreName(value.toInt()));
		} else if (value == QLatin1String("CR")) {
			genres.append("Cover");
		} else if (value == QLatin1String("RX")) {
			genres.append("Remix");
		} else if (!value.isEmpty()) {
			const QRegularExpressionMatch match = genrePattern.match(value);
			TagLib::StringList found;
			const QString codes = match.captured(1);
			if (!codes.isEmpty()) {
				for (const QString &code : codes.mid(1, codes.size() - 2).split(QStringLiteral(")("))) {
					if (allDigits.match(code).hasMatch() && code.toInt() < kId3v1GenreCodes)
						found.append(genreName(code.toInt()));
					else if (code == QLatin1String("CR"))
						found.append("Cover");
					else if (code == QLatin1String("RX"))
						found.append("Remix");
					else
						found.append(toTag(code));
				}
			}
			QString name = match.captured(2);
			if (!name.isEmpty()) {
				if (name.startsWith(QLatin1String("((")))
					name.remove(0, 1); // mutagen "unescapes" the first parenthesis
				if (!found.contains(toTag(name)))
					found.append(toTag(name));
			}
			for (const TagLib::String &genre : found)
				genres.append(genre);
		}
	}
	return genres;
}

// The bytes of a frame's fields (after its header), or nothing for compressed or encrypted frames.
bool frameFieldBytes(const TagLib::ByteVector &data, const TagLib::ID3v2::Frame::Header *header, TagLib::ByteVector *fields)
{
	if (header->compression() || header->encryption())
		return false;
	constexpr unsigned int kDataLengthIndicatorBytes = 4;
	const unsigned int indicator = header->dataLengthIndicator() ? kDataLengthIndicatorBytes : 0;
	const unsigned int offset = header->size() + indicator;
	if (header->frameSize() <= indicator || data.size() <= offset)
		return false;
	*fields = data.mid(offset, std::min(header->frameSize() - indicator, data.size() - offset));
	return true;
}

// The null-separated strings of a text field in the given ID3v2 text encoding (1 and 2 are UTF-16, whose
// terminators are two bytes on even offsets).
TagLib::StringList encodedStrings(const TagLib::ByteVector &bytes, unsigned char encoding)
{
	const bool wide = encoding == 1 || encoding == 2;
	const TagLib::String::Type type = encoding == 1 ? TagLib::String::UTF16 : encoding == 2 ? TagLib::String::UTF16BE
		: encoding == 3 ? TagLib::String::UTF8 : TagLib::String::Latin1;
	TagLib::StringList strings;
	for (const TagLib::ByteVector &part : TagLib::ByteVectorList::split(bytes, wide ? TagLib::ByteVector(2, '\0') : TagLib::ByteVector(1, '\0'), wide ? 2 : 1))
		strings.append(TagLib::String(part, type));
	return strings;
}

// An ID3v2.2 frame TagLib cannot convert to ID3v2.4 keeps its 3-letter ID, and any save discards it, since ID3v2.4 only
// has 4-letter IDs. When its bytes are text (an encoding byte, then strings), it becomes a custom text field (TXXX)
// named after the old ID, so its value survives. Returns null for frames whose bytes are not text.
TagLib::ID3v2::Frame *customTextFrame(const TagLib::ByteVector &frameId, const TagLib::ByteVector &fields)
{
	constexpr unsigned char kLastTextEncoding = 3;
	constexpr unsigned int kEncodingBytes = 1;
	if (fields.isEmpty() || static_cast<unsigned char>(fields[0]) > kLastTextEncoding)
		return nullptr;
	TagLib::StringList values = encodedStrings(fields.mid(kEncodingBytes), static_cast<unsigned char>(fields[0]));
	while (!values.isEmpty() && values.back().isEmpty())
		values.erase(std::prev(values.end()));
	auto *custom = new TagLib::ID3v2::UserTextIdentificationFrame(TagLib::String::UTF8);
	custom->setDescription(TagLib::String(frameId, TagLib::String::Latin1));
	custom->setText(values);
	// TagLib's tag reader keeps only frames whose size is above zero, and a new frame gets its size when rendered.
	custom->render();
	return custom;
}

// ID3v2.2's private frame (PRV: an owner, a null, then data) has the same layout as ID3v2.4's PRIV, which TagLib
// does not convert to. Returns null when the owner has no null after it.
TagLib::ID3v2::Frame *privateFrame(const TagLib::ByteVector &fields)
{
	const int ownerEnd = fields.find('\0');
	if (ownerEnd < 0)
		return nullptr;
	constexpr int kOwnerTerminatorBytes = 1;
	auto *frame = new TagLib::ID3v2::PrivateFrame();
	frame->setOwner(TagLib::String(fields.mid(0, ownerEnd), TagLib::String::Latin1));
	frame->setData(fields.mid(ownerEnd + kOwnerTerminatorBytes));
	frame->render();
	return frame;
}

TagLib::String recordingDate(const TagLib::ID3v2::Tag *tag)
{
	const TagLib::ID3v2::FrameList &dates = tag->frameList("TDRC");
	return dates.isEmpty() ? TagLib::String() : dates.front()->toString();
}

// mutagen (the old app) writes a multi-line comment as several null-separated strings in one COMM frame.
// TagLib keeps only the first, and would write only that back on the next save. This factory lets TagLib
// build the frame, then reads the frame's own bytes and puts every string into the text, one per line.
class AppFrameFactory : public TagLib::ID3v2::FrameFactory {
public:
	// TagLib merges ID3v2.3's day (TDAT) and time (TIME) into the recording date (TDRC) when they are valid, and a
	// save discards every frame it could not convert. Merged frames are removed here, and the other discarded text
	// frames become custom fields. Discarded binary frames stay, and are reported as dropped (framesDroppedOnSave).
	void rebuildAggregateFrames(TagLib::ID3v2::Tag *tag) const override
	{
		const TagLib::String dateBefore = recordingDate(tag);
		FrameFactory::rebuildAggregateFrames(tag);
		const TagLib::String dateAfter = recordingDate(tag);
		const bool dayMerged = dateBefore.find("-") < 0 && dateAfter.find("-") >= 0;
		const bool timeMerged = dateBefore.find("T") < 0 && dateAfter.find("T") >= 0;
		const TagLib::ID3v2::FrameList &tagFrames = tag->frameList();
		const std::vector<TagLib::ID3v2::Frame *> frames(tagFrames.begin(), tagFrames.end());
		for (TagLib::ID3v2::Frame *frame : frames) {
			const TagLib::ByteVector frameId = frame->header()->frameID();
			if (!frame->header()->tagAlterPreservation() || !frameId.startsWith("T"))
				continue;
			if ((frameId == "TDAT" && dayMerged) || (frameId == "TIME" && timeMerged)) {
				tag->removeFrame(frame);
				continue;
			}
			const auto *unknown = dynamic_cast<const TagLib::ID3v2::UnknownFrame *>(frame);
			TagLib::ID3v2::Frame *custom = unknown ? customTextFrame(frameId, unknown->data()) : nullptr;
			if (!custom)
				continue;
			tag->removeFrame(frame);
			tag->addFrame(custom);
		}
	}

protected:
	// ID3v2.2's day (TDA) and time (TIM) get their ID3v2.3 IDs, so TagLib merges them into the recording date the
	// same way. They stay marked as discarded, like TagLib's own TDAT and TIME.
	bool updateFrame(TagLib::ID3v2::Frame::Header *header) const override
	{
		constexpr unsigned int kId3v22 = 2;
		if (header->version() == kId3v22 && (header->frameID() == "TDA" || header->frameID() == "TIM")) {
			header->setFrameID(header->frameID() == "TDA" ? "TDAT" : "TIME");
			return false;
		}
		return FrameFactory::updateFrame(header);
	}

	TagLib::ID3v2::Frame *createFrame(const TagLib::ByteVector &data, TagLib::ID3v2::Frame::Header *header,
		const TagLib::ID3v2::Header *tagHeader) const override
	{
		TagLib::ID3v2::Frame *frame = FrameFactory::createFrame(data, header, tagHeader);
		// The frame owns its header, and some frames replace (and delete) the one passed in, such as the ID3v2.2
		// picture frame: only the frame's own header may be used from here on.
		if (!frame)
			return frame;
		const TagLib::ID3v2::Frame::Header *frameHeader = frame->header();
		TagLib::ByteVector fields;
		// Compressed or encrypted frames keep TagLib's own reading.
		if (!frameHeader || !frameFieldBytes(data, frameHeader, &fields))
			return frame;
		constexpr unsigned int kId3v22FrameIdBytes = 3;
		if (frameHeader->frameID().size() == kId3v22FrameIdBytes) {
			TagLib::ID3v2::Frame *converted = frameHeader->frameID() == "PRV" ? privateFrame(fields)
				: customTextFrame(frameHeader->frameID(), fields);
			if (converted) {
				delete frame;
				return converted;
			}
			return frame;
		}
		const auto encoding = static_cast<unsigned char>(fields[0]);
		if (auto *comment = dynamic_cast<TagLib::ID3v2::CommentsFrame *>(frame)) {
			constexpr unsigned int kEncodingAndLanguageBytes = 4;
			const TagLib::StringList parts = encodedStrings(fields.mid(kEncodingAndLanguageBytes), encoding);
			constexpr unsigned int kDescriptionAndOneText = 2;
			if (parts.size() > kDescriptionAndOneText) {
				TagLib::StringList lines;
				for (auto part = std::next(parts.begin()); part != parts.end(); ++part)
					lines.append(*part);
				comment->setText(lines.toString("\n"));
			}
		} else if (frameHeader->frameID() == "TCON") {
			// The genre as mutagen shows it, from the raw text (TagLib rewrites genres with its own name list).
			constexpr unsigned int kEncodingBytes = 1;
			if (auto *genre = dynamic_cast<TagLib::ID3v2::TextIdentificationFrame *>(frame))
				genre->setText(appGenres(encodedStrings(fields.mid(kEncodingBytes), encoding)));
		}
		return frame;
	}
};

AppFrameFactory *appFrameFactory()
{
	static AppFrameFactory factory;
	return &factory;
}

struct OpenFile {
	// Reading opens the file read-only, so scanning a real library cannot change it. TagLib does not own the
	// stream and it must outlive the file: members are destroyed in reverse order, the reference first.
	std::unique_ptr<TagLib::FileStream> stream;
	std::unique_ptr<TagLib::FileRef> reference;
	TagFamily family = TagFamily::None;
	QString typeName;
	TagLib::MPEG::File *mpeg = nullptr;
	TagLib::RIFF::WAV::File *wav = nullptr;
	TagLib::RIFF::AIFF::File *aiff = nullptr;
	TagLib::FLAC::File *flac = nullptr;
	TagLib::MP4::File *mp4 = nullptr;
	TagLib::ASF::File *asf = nullptr;
	TagLib::Ogg::XiphComment *xiph = nullptr; // FLAC, Ogg Vorbis and Opus

	// The ID3v2 tag. MP3 creates it when asked; WAV and AIFF always have one in memory.
	TagLib::ID3v2::Tag *id3(bool create) const
	{
		if (mpeg)
			return mpeg->ID3v2Tag(create);
		if (wav)
			return wav->ID3v2Tag();
		if (aiff)
			return aiff->tag();
		return nullptr;
	}
};

// mutagen's find_id3v1 and ParseID3v1: an ID3v1 tag in the last 128 bytes (not the "TAG" inside an APEv2
// footer), with each value added to the ID3v2 tag only where it has no frame of that kind, as mutagen loads it.
// Text is cut at the first null, stripped and read as Latin-1. TagLib's own ID3v1 reader cuts and strips differently.
void mergeId3v1(const OpenFile &opened, TagLib::ID3v2::Tag *tag)
{
	constexpr long kId3v1Bytes = 128;
	const TagLib::ByteVector apeFooter("APETAGEX");
	const long extraRead = apeFooter.find("TAG");
	TagLib::IOStream *stream = opened.stream.get();
	const long readBytes = kId3v1Bytes + extraRead;
	stream->seek(std::max<TagLib::offset_t>(0, stream->length() - readBytes), TagLib::IOStream::Beginning);
	const TagLib::ByteVector data = stream->readBlock(static_cast<size_t>(readBytes));
	const int tagIndex = data.find("TAG");
	if (tagIndex < 0)
		return;
	const int apeIndex = data.find(apeFooter);
	if (apeIndex >= 0 && tagIndex == apeIndex + extraRead)
		return;
	const TagLib::ByteVector v1 = data.mid(tagIndex);
	constexpr unsigned int kShortestTag = 124;
	constexpr unsigned int kTextBytes = 30;
	if (v1.size() < kShortestTag || v1.size() > kId3v1Bytes)
		return;
	const unsigned int yearBytes = v1.size() - kShortestTag;
	constexpr unsigned int kTitleOffset = 3;
	const unsigned int artistOffset = kTitleOffset + kTextBytes;
	const unsigned int albumOffset = artistOffset + kTextBytes;
	const unsigned int yearOffset = albumOffset + kTextBytes;
	const unsigned int commentOffset = yearOffset + yearBytes;
	const unsigned int genreOffset = commentOffset + kTextBytes;
	const auto text = [&v1](unsigned int offset, unsigned int length) {
		TagLib::ByteVector bytes = v1.mid(offset, length);
		const int end = bytes.find('\0');
		if (end >= 0)
			bytes = bytes.mid(0, end);
		return TagLib::String(bytes, TagLib::String::Latin1).stripWhiteSpace();
	};
	TagLib::ByteVector comment = v1.mid(commentOffset, kTextBytes);
	int track = 0;
	constexpr unsigned int kTrackMarker = kTextBytes - 2;
	if (comment[kTrackMarker] == 0) { // ID3v1.1: the comment's last byte is the track
		track = static_cast<unsigned char>(comment[kTextBytes - 1]);
		comment = comment.mid(0, kTrackMarker);
	}
	const auto addText = [tag](const char *frameId, const TagLib::String &value) {
		if (value.isEmpty() || !tag->frameList(frameId).isEmpty())
			return;
		auto *frame = new TagLib::ID3v2::TextIdentificationFrame(TagLib::ByteVector(frameId), TagLib::String::Latin1);
		frame->setText(value);
		tag->addFrame(frame);
	};
	addText("TIT2", text(kTitleOffset, kTextBytes));
	addText("TPE1", text(artistOffset, kTextBytes));
	addText("TALB", text(albumOffset, kTextBytes));
	addText("TDRC", text(yearOffset, yearBytes));
	const TagLib::String commentText = [&comment]() {
		TagLib::ByteVector bytes = comment;
		const int end = bytes.find('\0');
		if (end >= 0)
			bytes = bytes.mid(0, end);
		return TagLib::String(bytes, TagLib::String::Latin1).stripWhiteSpace();
	}();
	const TagLib::String v1CommentDescription("ID3v1 Comment");
	bool hasV1Comment = false;
	for (const TagLib::ID3v2::Frame *frame : tag->frameList("COMM"))
		if (const auto *existing = dynamic_cast<const TagLib::ID3v2::CommentsFrame *>(frame))
			hasV1Comment = hasV1Comment || (existing->description() == v1CommentDescription && existing->language() == TagLib::ByteVector(kDefaultCommentLanguage));
	if (!commentText.isEmpty() && !hasV1Comment) {
		auto *frame = new TagLib::ID3v2::CommentsFrame(TagLib::String::Latin1);
		frame->setLanguage(kDefaultCommentLanguage);
		frame->setDescription(v1CommentDescription);
		frame->setText(commentText);
		tag->addFrame(frame);
	}
	if (track)
		addText("TRCK", TagLib::String::number(track));
	const int genre = static_cast<unsigned char>(v1[genreOffset]);
	if (genre != kNoId3v1Genre && tag->frameList("TCON").isEmpty()) {
		auto *frame = new TagLib::ID3v2::TextIdentificationFrame("TCON", TagLib::String::Latin1);
		frame->setText(appGenres(TagLib::StringList(TagLib::String::number(genre))));
		tag->addFrame(frame);
	}
}

OpenFile openFile(const QString &path, bool forWriting)
{
	OpenFile opened;
	// Windows file names are UTF-16; an 8-bit name goes through the ANSI code page and loses other scripts.
#ifdef Q_OS_WIN
	const TagLib::FileName fileName(reinterpret_cast<const wchar_t *>(path.utf16()));
#else
	const QByteArray encodedName = QFile::encodeName(path);
	const TagLib::FileName fileName(encodedName.constData());
#endif
	opened.stream = std::make_unique<TagLib::FileStream>(fileName, !forWriting);
	if (!opened.stream->isOpen()) {
		opened.reference = std::make_unique<TagLib::FileRef>();
		return opened;
	}
	opened.reference = std::make_unique<TagLib::FileRef>(opened.stream.get());
	TagLib::File *file = opened.reference->file();
	if (!file)
		return opened;
	// Files with ID3v2 tags are opened again, on the same stream, with the frame factory above. The stream is
	// rewound first: the RIFF (WAV, AIFF) reader starts where the first reading left it.
	opened.stream->seek(0);
	TagLib::File *reopened = nullptr;
	if (dynamic_cast<TagLib::MPEG::File *>(file))
		reopened = new TagLib::MPEG::File(opened.stream.get(), true, TagLib::AudioProperties::Average, appFrameFactory());
	else if (dynamic_cast<TagLib::RIFF::WAV::File *>(file))
		reopened = new TagLib::RIFF::WAV::File(opened.stream.get(), true, TagLib::AudioProperties::Average, appFrameFactory());
	else if (dynamic_cast<TagLib::RIFF::AIFF::File *>(file))
		reopened = new TagLib::RIFF::AIFF::File(opened.stream.get(), true, TagLib::AudioProperties::Average, appFrameFactory());
	if (reopened) {
		opened.reference = std::make_unique<TagLib::FileRef>(reopened);
		file = opened.reference->file();
	}
	if ((opened.mpeg = dynamic_cast<TagLib::MPEG::File *>(file))) {
		const auto *properties = opened.mpeg->audioProperties();
		const bool adts = properties && properties->isADTS();
		opened.typeName = adts ? QStringLiteral("MPEG::File (ADTS)") : QStringLiteral("MPEG::File");
		// The app reads raw .aac with mutagen's AAC class, which has no tags at all.
		opened.family = adts ? TagFamily::None : TagFamily::Id3;
		if (!adts)
			mergeId3v1(opened, opened.mpeg->ID3v2Tag(true));
	} else if ((opened.wav = dynamic_cast<TagLib::RIFF::WAV::File *>(file))) {
		opened.typeName = QStringLiteral("RIFF::WAV::File");
		opened.family = TagFamily::Id3;
	} else if ((opened.aiff = dynamic_cast<TagLib::RIFF::AIFF::File *>(file))) {
		opened.typeName = QStringLiteral("RIFF::AIFF::File");
		opened.family = TagFamily::Id3;
	} else if ((opened.flac = dynamic_cast<TagLib::FLAC::File *>(file))) {
		opened.typeName = QStringLiteral("FLAC::File");
		opened.family = TagFamily::Vorbis;
		opened.xiph = opened.flac->xiphComment(forWriting);
	} else if (auto *vorbis = dynamic_cast<TagLib::Ogg::Vorbis::File *>(file)) {
		opened.typeName = QStringLiteral("Ogg::Vorbis::File");
		opened.family = TagFamily::Vorbis;
		opened.xiph = vorbis->tag();
	} else if (auto *opus = dynamic_cast<TagLib::Ogg::Opus::File *>(file)) {
		opened.typeName = QStringLiteral("Ogg::Opus::File");
		opened.family = TagFamily::Vorbis;
		opened.xiph = opus->tag();
	} else if ((opened.mp4 = dynamic_cast<TagLib::MP4::File *>(file))) {
		opened.typeName = QStringLiteral("MP4::File");
		opened.family = TagFamily::Mp4;
	} else if ((opened.asf = dynamic_cast<TagLib::ASF::File *>(file))) {
		opened.typeName = QStringLiteral("ASF::File");
		opened.family = TagFamily::Asf;
	} else {
		opened.typeName = QStringLiteral("other");
	}
	return opened;
}

// ---- Reading: metadata.read_field ----

QString frameDescription(const TagLib::ID3v2::Frame *frame)
{
	if (const auto *comment = dynamic_cast<const TagLib::ID3v2::CommentsFrame *>(frame))
		return fromTag(comment->description());
	if (const auto *lyrics = dynamic_cast<const TagLib::ID3v2::UnsynchronizedLyricsFrame *>(frame))
		return fromTag(lyrics->description());
	return {};
}

QString frameText(const TagLib::ID3v2::Frame *frame)
{
	if (const auto *text = dynamic_cast<const TagLib::ID3v2::TextIdentificationFrame *>(frame))
		return joinLines(text->fieldList());
	if (const auto *comment = dynamic_cast<const TagLib::ID3v2::CommentsFrame *>(frame))
		return fromTag(comment->text()); // all lines, thanks to AppFrameFactory
	if (const auto *lyrics = dynamic_cast<const TagLib::ID3v2::UnsynchronizedLyricsFrame *>(frame))
		return fromTag(lyrics->text());
	return fromTag(frame->toString());
}

// read_field and set_field both pick the first frame without a description, else the first frame.
TagLib::ID3v2::Frame *chosenFrame(const TagLib::ID3v2::Tag *tag, const char *frameId)
{
	const TagLib::ID3v2::FrameList &frames = tag->frameList(TagLib::ByteVector(frameId));
	if (frames.isEmpty())
		return nullptr;
	for (TagLib::ID3v2::Frame *frame : frames)
		if (frameDescription(frame).isEmpty())
			return frame;
	return frames.front();
}

bool isTrackOrDisc(const QString &id)
{
	return id == QLatin1String("tracknumber") || id == QLatin1String("discnumber");
}

TagLib::String vorbisTotalKey(const QString &id)
{
	return id == QLatin1String("tracknumber") ? TagLib::String("TRACKTOTAL") : TagLib::String("DISCTOTAL");
}

TagLib::StringList xiphValues(const TagLib::Ogg::XiphComment *xiph, const char *key)
{
	if (!xiph)
		return {};
	const TagLib::Ogg::FieldListMap &fields = xiph->fieldListMap();
	const auto found = fields.find(TagLib::String(key).upper());
	return found == fields.end() ? TagLib::StringList() : found->second;
}

QString mp4ItemText(const TagLib::MP4::Item &item, const char *key)
{
	const QByteArray name(key);
	if (name == "trkn" || name == "disk") {
		const TagLib::MP4::Item::IntPair pair = item.toIntPair();
		return pair.second ? QStringLiteral("%1/%2").arg(pair.first).arg(pair.second) : QString::number(pair.first);
	}
	switch (item.type()) {
	case TagLib::MP4::Item::Type::StringList:
		return joinLines(item.toStringList());
	case TagLib::MP4::Item::Type::ByteVectorList: {
		QStringList lines;
		for (const TagLib::ByteVector &bytes : item.toByteVectorList())
			lines.append(QString::fromUtf8(fromBytes(bytes)));
		return lines.join(QLatin1Char('\n'));
	}
	case TagLib::MP4::Item::Type::Int:
		return QString::number(item.toInt());
	case TagLib::MP4::Item::Type::UInt:
		return QString::number(item.toUInt());
	case TagLib::MP4::Item::Type::Byte:
		return QString::number(item.toByte());
	case TagLib::MP4::Item::Type::LongLong:
		return QString::number(item.toLongLong());
	case TagLib::MP4::Item::Type::Bool:
		return item.toBool() ? QStringLiteral("True") : QStringLiteral("False");
	default:
		return {};
	}
}

// ASF keeps title, author, copyright and description in its content description object, which TagLib
// exposes as plain accessors and mutagen as the keys Title, Author, Copyright and Description.
bool isAsfContentDescription(const QByteArray &key)
{
	return key == "Title" || key == "Author" || key == "Copyright" || key == "Description";
}

TagLib::String asfContentDescription(const TagLib::ASF::Tag *tag, const QByteArray &key)
{
	if (key == "Title")
		return tag->title();
	if (key == "Author")
		return tag->artist();
	if (key == "Copyright")
		return tag->copyright();
	return tag->comment();
}

QString asfAttributeText(const TagLib::ASF::Attribute &attribute)
{
	switch (attribute.type()) {
	case TagLib::ASF::Attribute::UnicodeType:
		return fromTag(attribute.toString());
	case TagLib::ASF::Attribute::DWordType:
		return QString::number(attribute.toUInt());
	case TagLib::ASF::Attribute::QWordType:
		return QString::number(attribute.toULongLong());
	case TagLib::ASF::Attribute::WordType:
		return QString::number(attribute.toUShort());
	case TagLib::ASF::Attribute::BoolType:
		return attribute.toBool() ? QStringLiteral("True") : QStringLiteral("False");
	default:
		return QString::fromUtf8(fromBytes(attribute.toByteVector()));
	}
}

QStringList asfValues(const TagLib::ASF::Tag *tag, const char *key)
{
	const QByteArray name(key);
	QStringList values;
	// mutagen keeps the first value of Title, Author, Copyright and Description in the content description
	// and further values as attributes of the same name.
	if (isAsfContentDescription(name) && !asfContentDescription(tag, name).isEmpty())
		values.append(fromTag(asfContentDescription(tag, name)));
	for (const TagLib::ASF::Attribute &attribute : tag->attribute(TagLib::String(key)))
		values.append(asfAttributeText(attribute));
	return values;
}

QString readField(const OpenFile &opened, const FieldKeys &keys)
{
	switch (opened.family) {
	case TagFamily::Id3: {
		const TagLib::ID3v2::Tag *tag = opened.id3(false);
		const TagLib::ID3v2::Frame *frame = tag ? chosenFrame(tag, keys.id3) : nullptr;
		return frame ? frameText(frame) : QString();
	}
	case TagFamily::Mp4: {
		const TagLib::MP4::Tag *tag = opened.mp4->tag();
		const TagLib::String key = latin1Key(keys.mp4);
		return tag && tag->contains(key) ? mp4ItemText(tag->item(key), keys.mp4) : QString();
	}
	case TagFamily::Vorbis: {
		const TagLib::StringList values = xiphValues(opened.xiph, keys.vorbis);
		const QString id = QString::fromLatin1(keys.id);
		if (isTrackOrDisc(id) && !values.isEmpty()) {
			const TagLib::StringList totals = xiphValues(opened.xiph, vorbisTotalKey(id).toCString());
			if (!totals.isEmpty() && !fromTag(values.front()).contains(QLatin1Char('/')))
				return fromTag(values.front()) + QLatin1Char('/') + fromTag(totals.front());
		}
		return joinLines(values);
	}
	case TagFamily::Asf:
		return asfValues(opened.asf->tag(), keys.asf).join(QLatin1Char('\n'));
	case TagFamily::None:
		break;
	}
	return {};
}

// ---- Reading: library.embedded_art ----

bool readableImage(const QByteArray &data)
{
	return !data.isEmpty() && data.size() <= kMaxArtBytes && !decodeArtwork(data).isNull();
}

struct PictureCandidate {
	bool front;
	QByteArray data;
};

QByteArray embeddedArt(const OpenFile &opened)
{
	// Every embedded picture in the app's order (FLAC blocks, APIC, covr, WM/Picture, METADATA_BLOCK_PICTURE),
	// then front covers first by a stable sort. The app sorts only FLAC blocks and APIC that way, so for Ogg and
	// Opus it can show a back cover stored before the front one; MP4 covr has no types and counts as front.
	std::vector<PictureCandidate> pictures;
	if (opened.flac)
		for (const TagLib::FLAC::Picture *picture : opened.flac->pictureList())
			pictures.push_back({picture->type() == TagLib::FLAC::Picture::FrontCover, fromBytes(picture->data())});
	if (const TagLib::ID3v2::Tag *tag = opened.id3(false))
		for (const TagLib::ID3v2::Frame *frame : tag->frameList("APIC"))
			if (const auto *apic = dynamic_cast<const TagLib::ID3v2::AttachedPictureFrame *>(frame))
				pictures.push_back({apic->type() == TagLib::ID3v2::AttachedPictureFrame::FrontCover, fromBytes(apic->picture())});
	if (opened.mp4 && opened.mp4->tag() && opened.mp4->tag()->contains("covr"))
		for (const TagLib::MP4::CoverArt &cover : opened.mp4->tag()->item("covr").toCoverArtList())
			pictures.push_back({true, fromBytes(cover.data())});
	if (opened.asf)
		for (const TagLib::ASF::Attribute &attribute : opened.asf->tag()->attribute("WM/Picture")) {
			const TagLib::ASF::Picture picture = attribute.toPicture();
			pictures.push_back({picture.type() == TagLib::ASF::Picture::FrontCover, fromBytes(picture.picture())});
		}
	if (opened.xiph)
		for (const TagLib::FLAC::Picture *picture : opened.xiph->pictureList())
			pictures.push_back({picture->type() == TagLib::FLAC::Picture::FrontCover, fromBytes(picture->data())});
	std::stable_sort(pictures.begin(), pictures.end(), [](const PictureCandidate &a, const PictureCandidate &b) { return a.front && !b.front; });
	for (const PictureCandidate &picture : pictures)
		if (readableImage(picture.data))
			return picture.data;
	return {};
}

// ---- Reading: library._read_track ----

// library.repair_windows_text: text that was really Windows-1252 but read as Latin-1.
// Code points for bytes 0x80..0x9F, from Python's cp1252 codec; 0 marks the bytes it cannot decode.
constexpr char16_t kUndefined = 0;
constexpr char16_t kCp1252High[] = {
	0x20AC, kUndefined, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, kUndefined, 0x017D, kUndefined,
	kUndefined, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, kUndefined, 0x017E, 0x0178,
};
constexpr char16_t kCp1252HighFirst = 0x80;
constexpr char16_t kCp1252HighLast = 0x9F;
constexpr char16_t kLatin1Last = 0xFF;

QString repairWindowsText(const QString &text)
{
	const auto inHighRange = [](QChar character) { return character.unicode() >= kCp1252HighFirst && character.unicode() <= kCp1252HighLast; };
	if (std::none_of(text.begin(), text.end(), inHighRange))
		return text;
	QString repaired;
	repaired.reserve(text.size());
	for (QChar character : text) {
		if (character.unicode() > kLatin1Last)
			return text; // not encodable as Latin-1: Python's encode fails and the text is kept
		if (!inHighRange(character)) {
			repaired.append(character);
			continue;
		}
		const char16_t decoded = kCp1252High[character.unicode() - kCp1252HighFirst];
		if (decoded == kUndefined)
			return text; // not decodable as cp1252
		repaired.append(QChar(decoded));
	}
	return repaired;
}

// library.tag_number: the leading digits, else 0.
int tagNumber(const QString &value)
{
	static const QRegularExpression leadingDigits(QStringLiteral("^\\d+"));
	const QRegularExpressionMatch match = leadingDigits.match(value);
	return match.hasMatch() ? match.captured().toInt() : 0;
}

// library.release_date
QString releaseDate(const QString &value)
{
	static const QRegularExpression datePattern(QStringLiteral("(?<!\\d)([12]\\d{3})(?:[-/.](\\d{1,2})(?:[-/.](\\d{1,2}))?)?(?!\\d)"));
	const QRegularExpressionMatch match = datePattern.match(value);
	if (!match.hasMatch())
		return {};
	const int year = match.captured(1).toInt();
	const int month = match.captured(2).isEmpty() ? 1 : match.captured(2).toInt();
	const int day = match.captured(3).isEmpty() ? 1 : match.captured(3).toInt();
	const QDate date(year, month, day);
	return date.isValid() ? date.toString(Qt::ISODate) : match.captured(1) + QStringLiteral("-01-01");
}

// library.tag_text: the first value of the first key that has one.
QString firstValue(const OpenFile &opened, const std::vector<const char *> &keys)
{
	for (const char *key : keys) {
		QString value;
		switch (opened.family) {
		case TagFamily::Id3:
			if (const TagLib::ID3v2::Tag *tag = opened.id3(false)) {
				const TagLib::ID3v2::FrameList &frames = tag->frameList(TagLib::ByteVector(key));
				if (!frames.isEmpty()) {
					const QStringList lines = frameText(frames.front()).split(QLatin1Char('\n'));
					value = lines.first();
				}
			}
			break;
		case TagFamily::Mp4:
			if (const TagLib::MP4::Tag *tag = opened.mp4->tag(); tag && tag->contains(latin1Key(key)))
				value = mp4ItemText(tag->item(latin1Key(key)), key).section(QLatin1Char('\n'), 0, 0);
			break;
		case TagFamily::Vorbis: {
			const TagLib::StringList values = xiphValues(opened.xiph, key);
			value = values.isEmpty() ? QString() : fromTag(values.front());
			break;
		}
		case TagFamily::Asf: {
			const QStringList values = asfValues(opened.asf->tag(), key);
			value = values.isEmpty() ? QString() : values.first();
			break;
		}
		case TagFamily::None:
			break;
		}
		if (!value.isEmpty())
			return repairWindowsText(value);
	}
	return {};
}

// The keys library._read_track tries, per family (it tries them all on every tag type; only these can match).
struct LibraryKeys {
	std::vector<const char *> title, artist, album, date, albumArtist, track, disc;
};

LibraryKeys libraryKeys(TagFamily family)
{
	switch (family) {
	case TagFamily::Id3: return {{"TIT2"}, {"TPE1"}, {"TALB"}, {"TDRC", "TYER"}, {"TPE2"}, {"TRCK"}, {"TPOS"}};
	case TagFamily::Mp4: return {{"\251nam"}, {"\251ART"}, {"\251alb"}, {"\251day"}, {"aART"}, {}, {}};
	case TagFamily::Vorbis: return {{"title"}, {"artist"}, {"album"}, {"date", "year", "originaldate"}, {"albumartist"}, {"tracknumber"}, {"discnumber"}};
	case TagFamily::Asf: return {{"Title"}, {"Author"}, {"WM/AlbumTitle"}, {"WM/Year"}, {"WM/AlbumArtist"}, {"WM/TrackNumber"}, {"WM/PartOfSet"}};
	case TagFamily::None: break;
	}
	return {};
}

QJsonObject libraryRead(const OpenFile &opened, const QString &path)
{
	const LibraryKeys keys = libraryKeys(opened.family);
	const QString title = firstValue(opened, keys.title);
	int number = tagNumber(firstValue(opened, keys.track));
	int disc = tagNumber(firstValue(opened, keys.disc));
	if (opened.mp4 && opened.mp4->tag()) {
		if (opened.mp4->tag()->contains("trkn"))
			number = opened.mp4->tag()->item("trkn").toIntPair().first;
		if (opened.mp4->tag()->contains("disk"))
			disc = opened.mp4->tag()->item("disk").toIntPair().first;
	}
	constexpr double kMillisecondsPerSecond = 1000.0;
	const TagLib::AudioProperties *properties = opened.reference->audioProperties();
	return QJsonObject{
		{QStringLiteral("title"), title.isEmpty() ? QFileInfo(path).completeBaseName() : title},
		{QStringLiteral("artist"), firstValue(opened, keys.artist)},
		{QStringLiteral("album"), firstValue(opened, keys.album)},
		{QStringLiteral("release_date"), releaseDate(firstValue(opened, keys.date))},
		{QStringLiteral("album_artist"), firstValue(opened, keys.albumArtist)},
		{QStringLiteral("number"), number},
		{QStringLiteral("disc"), disc},
		{QStringLiteral("seconds"), properties ? properties->lengthInMilliseconds() / kMillisecondsPerSecond : 0.0},
	};
}

// ---- Writing: metadata.set_field ----

// Where set_field stores one value per line (str.splitlines), this port does the same, except for the free
// text of comment and lyrics: those are stored as one value with its line breaks, as ID3 COMM and USLT
// already are. TagLib drops empty Vorbis values (a blank line in lyrics) and cannot keep the order of
// several WMA values, so one value per line would not survive. The app reads both forms as the same text.
bool isFreeText(const char *key)
{
	static const QList<QByteArray> freeTextKeys = {"\251cmt", "\251lyr", "comment", "lyrics", "Description", "WM/Lyrics"};
	return freeTextKeys.contains(QByteArray(key));
}

QStringList valueLines(const char *key, const QString &text)
{
	if (text.isEmpty())
		return {};
	return isFreeText(key) ? QStringList{text} : splitLines(text);
}

QString setId3Field(TagLib::ID3v2::Tag *tag, const char *frameId, const QString &text)
{
	TagLib::ID3v2::Frame *existing = chosenFrame(tag, frameId);
	TagLib::ByteVector language(kDefaultCommentLanguage);
	TagLib::String description;
	if (const auto *comment = dynamic_cast<const TagLib::ID3v2::CommentsFrame *>(existing)) {
		language = comment->language();
		description = comment->description();
	} else if (const auto *lyrics = dynamic_cast<const TagLib::ID3v2::UnsynchronizedLyricsFrame *>(existing)) {
		language = lyrics->language();
		description = lyrics->description();
	}
	if (existing)
		tag->removeFrame(existing);
	if (text.isEmpty())
		return {};
	const QByteArray id(frameId);
	if (id == "COMM") {
		// mutagen stores the comment's lines as separate strings; CommentsFrame holds one string, so the
		// lines stay together with their line breaks. read_field shows both the same way.
		auto *comment = new TagLib::ID3v2::CommentsFrame(TagLib::String::UTF8);
		comment->setLanguage(language);
		comment->setDescription(description);
		comment->setText(toTag(text));
		tag->addFrame(comment);
	} else if (id == "USLT") {
		auto *lyrics = new TagLib::ID3v2::UnsynchronizedLyricsFrame(TagLib::String::UTF8);
		lyrics->setLanguage(language);
		lyrics->setDescription(description);
		lyrics->setText(toTag(text));
		tag->addFrame(lyrics);
	} else {
		auto *frame = new TagLib::ID3v2::TextIdentificationFrame(TagLib::ByteVector(frameId), TagLib::String::UTF8);
		frame->setText(toTagList(splitLines(text)));
		tag->addFrame(frame);
	}
	return {};
}

QString setMp4Field(TagLib::MP4::Tag *tag, const char *rawKey, const QString &text)
{
	const TagLib::String key = latin1Key(rawKey);
	const QByteArray name(rawKey);
	if (text.isEmpty()) {
		tag->removeItem(key);
		return {};
	}
	if (name == "trkn" || name == "disk") {
		const QStringList parts = text.split(QLatin1Char('/'));
		if (parts.size() > 2)
			return QStringLiteral("Use number or number/total");
		bool numberOk = false;
		bool totalOk = true;
		const int number = parts.at(0).trimmed().toInt(&numberOk);
		const int total = parts.size() == 2 ? parts.at(1).trimmed().toInt(&totalOk) : 0;
		if (!numberOk || !totalOk)
			return QStringLiteral("not a whole number");
		if (std::min(number, total) < 0 || std::max(number, total) > kMaxMp4Number)
			return QStringLiteral("Track and disc numbers must be between 0 and 65535");
		tag->setItem(key, TagLib::MP4::Item(number, total));
	} else if (name == "tmpo") {
		bool ok = false;
		const int beats = text.trimmed().toInt(&ok);
		if (!ok)
			return QStringLiteral("not a whole number");
		tag->setItem(key, TagLib::MP4::Item(beats));
	} else {
		// Plain atoms and ----:com.apple.iTunes freeform atoms both take UTF-8 text lines.
		tag->setItem(key, TagLib::MP4::Item(toTagList(valueLines(rawKey, text))));
	}
	return {};
}

void setVorbisField(TagLib::Ogg::XiphComment *xiph, const QString &id, const char *rawKey, const QString &text)
{
	const TagLib::String key(rawKey);
	if (text.isEmpty()) {
		xiph->removeFields(key);
		if (isTrackOrDisc(id))
			xiph->removeFields(vorbisTotalKey(id));
		return;
	}
	if (isTrackOrDisc(id)) {
		const qsizetype separator = text.indexOf(QLatin1Char('/'));
		xiph->addField(key, toTag(separator < 0 ? text : text.left(separator)), true);
		if (separator >= 0)
			xiph->addField(vorbisTotalKey(id), toTag(text.mid(separator + 1)), true);
		else
			xiph->removeFields(vorbisTotalKey(id));
		return;
	}
	xiph->removeFields(key);
	for (const QString &line : valueLines(rawKey, text))
		xiph->addField(key, toTag(line), false);
}

void setAsfField(TagLib::ASF::Tag *tag, const char *rawKey, const QString &text)
{
	const QByteArray name(rawKey);
	tag->removeItem(TagLib::String(rawKey));
	QStringList lines = valueLines(rawKey, text);
	if (isAsfContentDescription(name)) {
		// The content description holds one string per field; any further lines become attributes.
		const TagLib::String value = toTag(lines.isEmpty() ? QString() : lines.takeFirst());
		if (name == "Title")
			tag->setTitle(value);
		else if (name == "Author")
			tag->setArtist(value);
		else if (name == "Copyright")
			tag->setCopyright(value);
		else
			tag->setComment(value);
	}
	if (lines.isEmpty())
		return;
	TagLib::ASF::AttributeList values;
	for (const QString &line : lines)
		values.append(TagLib::ASF::Attribute(toTag(line)));
	tag->setAttribute(TagLib::String(rawKey), values);
}

// ---- Writing: metadata.replace_artwork ----

struct CoverImage {
	QByteArray data;
	QString mime;
	int width = 0;
	int height = 0;
	int depth = 0;
};

// TagLib's picture lists own their pictures and are implicitly shared: removing a picture while a copy of the
// list is alive frees it twice. So the pictures to keep are copied out (rendered), all are cleared, and the
// kept ones are added back.
std::vector<TagLib::ByteVector> keptPictures(const TagLib::List<TagLib::FLAC::Picture *> &pictures, bool adding)
{
	std::vector<TagLib::ByteVector> kept;
	if (adding)
		for (const TagLib::FLAC::Picture *picture : pictures)
			if (picture->type() != TagLib::FLAC::Picture::FrontCover)
				kept.push_back(picture->render());
	return kept;
}

TagLib::FLAC::Picture *newFlacPicture(const CoverImage &cover)
{
	auto *picture = new TagLib::FLAC::Picture;
	picture->setType(TagLib::FLAC::Picture::FrontCover);
	picture->setMimeType(toTag(cover.mime));
	picture->setDescription(toTag(kFrontCoverDescription));
	picture->setWidth(cover.width);
	picture->setHeight(cover.height);
	picture->setColorDepth(cover.depth);
	picture->setData(toBytes(cover.data));
	return picture;
}

void replaceArtwork(const OpenFile &opened, const CoverImage &cover)
{
	const bool adding = !cover.data.isEmpty();
	if (!adding && opened.xiph) {
		opened.xiph->removeAllPictures();
		opened.xiph->removeFields("COVERART");
		opened.xiph->removeFields("COVERARTMIME");
	}
	if (opened.family == TagFamily::Id3) {
		TagLib::ID3v2::Tag *tag = opened.id3(true);
		const TagLib::ID3v2::FrameList frames = tag->frameList("APIC");
		for (TagLib::ID3v2::Frame *frame : frames) {
			const auto *apic = dynamic_cast<const TagLib::ID3v2::AttachedPictureFrame *>(frame);
			if (!adding || (apic && apic->type() == TagLib::ID3v2::AttachedPictureFrame::FrontCover))
				tag->removeFrame(frame);
		}
		if (!adding)
			return;
		// A remaining (non-front) picture may already use the description; mutagen keys APIC frames by it.
		const auto descriptionTaken = [tag](const QString &description) {
			for (const TagLib::ID3v2::Frame *frame : tag->frameList("APIC"))
				if (const auto *apic = dynamic_cast<const TagLib::ID3v2::AttachedPictureFrame *>(frame); apic && fromTag(apic->description()) == description)
					return true;
			return false;
		};
		QString description = kFrontCoverDescription;
		for (int number = 2; descriptionTaken(description); ++number)
			description = QStringLiteral("%1 (%2)").arg(kFrontCoverDescription).arg(number);
		auto *apic = new TagLib::ID3v2::AttachedPictureFrame;
		apic->setTextEncoding(TagLib::String::UTF8);
		apic->setMimeType(toTag(cover.mime));
		apic->setType(TagLib::ID3v2::AttachedPictureFrame::FrontCover);
		apic->setDescription(toTag(description));
		apic->setPicture(toBytes(cover.data));
		tag->addFrame(apic);
	} else if (opened.mp4) {
		TagLib::MP4::Tag *tag = opened.mp4->tag();
		if (!adding) {
			tag->removeItem("covr");
			return;
		}
		const auto format = cover.mime == QLatin1String("image/png") ? TagLib::MP4::CoverArt::PNG : TagLib::MP4::CoverArt::JPEG;
		TagLib::MP4::CoverArtList covers;
		covers.append(TagLib::MP4::CoverArt(format, toBytes(cover.data)));
		if (tag->contains("covr")) {
			const TagLib::MP4::CoverArtList old = tag->item("covr").toCoverArtList();
			for (auto it = std::next(old.begin(), old.isEmpty() ? 0 : 1); it != old.end(); ++it)
				covers.append(*it);
		}
		tag->setItem("covr", TagLib::MP4::Item(covers));
	} else if (opened.flac) {
		const std::vector<TagLib::ByteVector> kept = keptPictures(opened.flac->pictureList(), adding);
		opened.flac->removePictures();
		for (const TagLib::ByteVector &picture : kept)
			opened.flac->addPicture(new TagLib::FLAC::Picture(picture));
		if (adding)
			opened.flac->addPicture(newFlacPicture(cover));
	} else if (opened.asf) {
		TagLib::ASF::Tag *tag = opened.asf->tag();
		if (!adding) {
			tag->removeItem("WM/Picture");
			return;
		}
		TagLib::ASF::Picture picture;
		picture.setType(TagLib::ASF::Picture::FrontCover);
		picture.setMimeType(toTag(cover.mime));
		picture.setDescription(toTag(kFrontCoverDescription));
		picture.setPicture(toBytes(cover.data));
		TagLib::ASF::AttributeList values;
		values.append(TagLib::ASF::Attribute(picture));
		for (const TagLib::ASF::Attribute &old : tag->attribute("WM/Picture"))
			if (old.toPicture().type() != TagLib::ASF::Picture::FrontCover)
				values.append(old);
		tag->setAttribute("WM/Picture", values);
	} else if (opened.xiph) {
		// Ogg Vorbis and Opus: pictures live in METADATA_BLOCK_PICTURE comments.
		opened.xiph->removeFields("COVERART");
		opened.xiph->removeFields("COVERARTMIME");
		const std::vector<TagLib::ByteVector> kept = keptPictures(opened.xiph->pictureList(), adding);
		opened.xiph->removeAllPictures();
		for (const TagLib::ByteVector &picture : kept)
			opened.xiph->addPicture(new TagLib::FLAC::Picture(picture));
		if (adding)
			opened.xiph->addPicture(newFlacPicture(cover));
	}
}

// What an ID3v2.4 save leaves out, as "ID: value" (or the byte count when the frame has no text): frames still
// having an ID3v2.2 ID, which ID3v2.4 cannot hold, and frames marked to be discarded when the tag changes (TagLib
// marks the ones it cannot convert, such as EQUA and RVAD). Empty frames are left out too, but hold nothing.
QStringList framesDroppedOnSave(const OpenFile &opened)
{
	QStringList dropped;
	const TagLib::ID3v2::Tag *tag = opened.id3(false);
	if (!tag)
		return dropped;
	constexpr unsigned int kId3v24FrameIdBytes = 4;
	for (const TagLib::ID3v2::Frame *frame : tag->frameList()) {
		const TagLib::ID3v2::Frame::Header *header = frame->header();
		if (header->frameID().size() == kId3v24FrameIdBytes && !header->tagAlterPreservation())
			continue;
		const QString text = fromTag(frame->toString());
		dropped.append(QStringLiteral("%1: %2").arg(QString::fromLatin1(header->frameID().data(), header->frameID().size()),
			text.isEmpty() ? QStringLiteral("%1 bytes").arg(header->frameSize()) : text));
	}
	return dropped;
}

// Saves only the tags mutagen would write: ID3v2.4 for MP3, WAV and AIFF, without adding ID3v1 (TagLib's
// plain MPEG save() copies the tag into ID3v1) and without touching a WAV's RIFF INFO chunk.
bool saveFile(const OpenFile &opened)
{
	if (opened.mpeg)
		return opened.mpeg->save(TagLib::MPEG::File::ID3v2, TagLib::File::StripNone, TagLib::ID3v2::v4, TagLib::File::DoNotDuplicate);
	if (opened.wav)
		return opened.wav->save(TagLib::RIFF::WAV::File::ID3v2, TagLib::File::StripNone, TagLib::ID3v2::v4);
	if (opened.aiff)
		return opened.aiff->save(TagLib::ID3v2::v4);
	return opened.reference->save();
}
} // namespace

QString libraryReleaseDate(const QString &value)
{
	return releaseDate(value);
}

QString familyName(TagFamily family)
{
	switch (family) {
	case TagFamily::Id3: return QStringLiteral("id3");
	case TagFamily::Mp4: return QStringLiteral("mp4");
	case TagFamily::Vorbis: return QStringLiteral("vorbis");
	case TagFamily::Asf: return QStringLiteral("asf");
	case TagFamily::None: break;
	}
	return QStringLiteral("none");
}

QStringList fieldIds()
{
	QStringList ids;
	for (const FieldKeys &keys : kFields)
		ids.append(QString::fromLatin1(keys.id));
	return ids;
}

TagReport readTags(const QString &path)
{
	TagReport report;
	const OpenFile opened = openFile(path, false);
	report.opened = opened.reference->file() != nullptr;
	report.fileType = opened.typeName;
	report.family = opened.family;
	if (!report.opened)
		return report;
	for (const FieldKeys &keys : kFields)
		report.fields.insert(QString::fromLatin1(keys.id), readField(opened, keys));
	report.artwork = embeddedArt(opened);
	report.library = libraryRead(opened, path);
	report.hasId3v1 = opened.mpeg && opened.mpeg->hasID3v1Tag();
	report.hasRiffInfo = opened.wav && opened.wav->hasInfoTag();
	return report;
}

namespace {
// set_field for every given field, in the file's family (an empty value deletes the field). Returns the first
// field's error, as "field: reason", or an empty string.
QString applyFields(const OpenFile &opened, const QMap<QString, QString> &fields)
{
	for (auto field = fields.cbegin(); field != fields.cend(); ++field) {
		const FieldKeys *keys = fieldKeys(field.key());
		if (!keys)
			return QStringLiteral("unknown field %1").arg(field.key());
		QString error;
		switch (opened.family) {
		case TagFamily::Id3: error = setId3Field(opened.id3(true), keys->id3, field.value()); break;
		case TagFamily::Mp4: error = setMp4Field(opened.mp4->tag(), keys->mp4, field.value()); break;
		case TagFamily::Vorbis: setVorbisField(opened.xiph, field.key(), keys->vorbis, field.value()); break;
		case TagFamily::Asf: setAsfField(opened.asf->tag(), keys->asf, field.value()); break;
		case TagFamily::None: break;
		}
		if (!error.isEmpty())
			return QStringLiteral("%1: %2").arg(field.key(), error);
	}
	return {};
}

// metadata.write_metadata's cover check: only JPEG and PNG covers, at most MAX_ART_BYTES; empty bytes remove covers.
QString coverFromBytes(const QByteArray &data, CoverImage *cover)
{
	cover->data = data;
	if (data.isEmpty())
		return {};
	if (data.size() > kMaxArtBytes)
		return QStringLiteral("Cover images must be 20 MB or smaller.");
	const QImage image = QImage::fromData(data);
	const bool png = data.startsWith("\x89PNG\r\n\x1a\n");
	const bool jpeg = data.startsWith("\xff\xd8\xff");
	if (image.isNull() || !(png || jpeg))
		return QStringLiteral("Choose a JPEG or PNG cover image.");
	cover->mime = png ? QStringLiteral("image/png") : QStringLiteral("image/jpeg");
	cover->width = image.width();
	cover->height = image.height();
	cover->depth = image.hasAlphaChannel() ? kDepthWithAlpha : kDepthWithoutAlpha;
	return {};
}
} // namespace

QString writeTags(const QString &path, const QMap<QString, QString> &fields, const QByteArray *artwork, QStringList *dropped)
{
	const OpenFile opened = openFile(path, true);
	if (!opened.reference->file())
		return QStringLiteral("TagLib cannot open the file");
	if (opened.family == TagFamily::None)
		return QStringLiteral("This audio format does not support writable tags.");
	const QString fieldError = applyFields(opened, fields);
	if (!fieldError.isEmpty())
		return fieldError;
	if (artwork) {
		CoverImage cover;
		const QString coverError = coverFromBytes(*artwork, &cover);
		if (!coverError.isEmpty())
			return coverError;
		replaceArtwork(opened, cover);
	}
	if (dropped)
		*dropped = framesDroppedOnSave(opened);
	return saveFile(opened) ? QString() : QStringLiteral("TagLib could not save the file");
}

// ---- The "All tags" tab: generic properties of the family's tag ----

namespace {
TagLib::Tag *familyTag(const OpenFile &opened)
{
	switch (opened.family) {
	case TagFamily::Id3: return opened.id3(true);
	case TagFamily::Vorbis: return opened.xiph;
	case TagFamily::Mp4: return opened.mp4->tag();
	case TagFamily::Asf: return opened.asf->tag();
	case TagFamily::None: break;
	}
	return nullptr;
}

QStringList fromTagList(const TagLib::StringList &values)
{
	QStringList result;
	for (const TagLib::String &value : values)
		result.append(fromTag(value));
	return result;
}

// WMA: TagLib's generic map rewrites every attribute it knows on each save (converting types, reordering values) and
// rejects names it does not know, so the tab lists the file's own names instead, as mutagen and the current tab do:
// Title, Author, Copyright, Description and Rating (the content description, plus further values stored as
// attributes of the same name), then every attribute. Binary and GUID attributes (such as WM/Picture) are unsupported.
const char *const kAsfContentDescriptionNames[] = {"Title", "Author", "Copyright", "Description", "Rating"};

bool isAsfText(const TagLib::ASF::Attribute &attribute)
{
	return attribute.type() != TagLib::ASF::Attribute::BytesType && attribute.type() != TagLib::ASF::Attribute::GuidType;
}

PropertyReport asfProperties(const TagLib::ASF::Tag *tag)
{
	PropertyReport report;
	report.opened = true;
	for (const char *name : kAsfContentDescriptionNames) {
		const QStringList values = asfValues(tag, name);
		if (!values.isEmpty())
			report.properties.insert(QString::fromLatin1(name), values);
	}
	for (const auto &[name, attributes] : tag->attributeListMap()) {
		const QString key = fromTag(name);
		if (report.properties.contains(key))
			continue; // a content description name, already listed with its extra values
		if (!std::all_of(attributes.begin(), attributes.end(), isAsfText)) {
			report.unsupported.append(key);
			continue;
		}
		QStringList values;
		for (const TagLib::ASF::Attribute &attribute : attributes)
			values.append(asfAttributeText(attribute));
		report.properties.insert(key, values);
	}
	return report;
}

void setAsfContentDescription(TagLib::ASF::Tag *tag, const QByteArray &name, const TagLib::String &value)
{
	if (name == "Title")
		tag->setTitle(value);
	else if (name == "Author")
		tag->setArtist(value);
	else if (name == "Copyright")
		tag->setCopyright(value);
	else if (name == "Description")
		tag->setComment(value);
	else
		tag->setRating(value);
}

// One attribute of the given type from the editor's text, or nothing when the text does not fit the type.
std::optional<TagLib::ASF::Attribute> asfAttribute(TagLib::ASF::Attribute::AttributeTypes type, const QString &text)
{
	bool ok = true;
	switch (type) {
	case TagLib::ASF::Attribute::DWordType: {
		const uint value = text.toUInt(&ok);
		return ok ? std::optional(TagLib::ASF::Attribute(static_cast<unsigned int>(value))) : std::nullopt;
	}
	case TagLib::ASF::Attribute::QWordType: {
		const qulonglong value = text.toULongLong(&ok);
		return ok ? std::optional(TagLib::ASF::Attribute(static_cast<unsigned long long>(value))) : std::nullopt;
	}
	case TagLib::ASF::Attribute::WordType: {
		const ushort value = text.toUShort(&ok);
		return ok ? std::optional(TagLib::ASF::Attribute(static_cast<unsigned short>(value))) : std::nullopt;
	}
	case TagLib::ASF::Attribute::BoolType:
		if (text == QLatin1String("True") || text == QLatin1String("False"))
			return TagLib::ASF::Attribute(text == QLatin1String("True"));
		return std::nullopt;
	default:
		return TagLib::ASF::Attribute(toTag(text));
	}
}

// Sets one name as the editor changed it; returns false (changing nothing) when a value does not fit the name's type.
bool setAsfProperty(TagLib::ASF::Tag *tag, const QString &key, const QStringList &values)
{
	const QByteArray name = key.toUtf8();
	const TagLib::String tagName = toTag(key);
	const bool contentDescription = std::any_of(std::begin(kAsfContentDescriptionNames), std::end(kAsfContentDescriptionNames),
		[&name](const char *candidate) { return name == candidate; });
	// mutagen's layout: the first value in the content description, the rest as Unicode attributes of the same name.
	QStringList attributeValues = values;
	if (contentDescription)
		setAsfContentDescription(tag, name, attributeValues.isEmpty() ? TagLib::String() : toTag(attributeValues.takeFirst()));
	// A changed name keeps the type its first stored value had (WM/TrackNumber may be a DWORD); a new one is text.
	const TagLib::ASF::AttributeList existing = tag->attribute(tagName);
	const auto type = existing.isEmpty() || contentDescription ? TagLib::ASF::Attribute::UnicodeType : existing.front().type();
	TagLib::ASF::AttributeList replacement;
	for (const QString &text : attributeValues) {
		const std::optional<TagLib::ASF::Attribute> attribute = asfAttribute(type, text);
		if (!attribute)
			return false;
		replacement.append(*attribute);
	}
	tag->removeItem(tagName);
	if (!replacement.isEmpty())
		tag->setAttribute(tagName, replacement);
	return true;
}
} // namespace

PropertyReport readProperties(const QString &path)
{
	PropertyReport report;
	const OpenFile opened = openFile(path, false);
	const TagLib::Tag *tag = opened.reference->file() ? familyTag(opened) : nullptr;
	report.opened = tag != nullptr;
	if (!tag)
		return report;
	report.droppedOnSave = framesDroppedOnSave(opened);
	if (opened.asf)
		return asfProperties(opened.asf->tag());
	const TagLib::PropertyMap map = tag->properties();
	for (const auto &[key, values] : map)
		report.properties.insert(fromTag(key), fromTagList(values));
	report.unsupported = fromTagList(map.unsupportedData());
	return report;
}

namespace {
// Applies the editor's changes on top of the family tag's current map (see writeProperties); what setProperties
// could not store goes to rejected.
void applyProperties(const OpenFile &opened, TagLib::Tag *tag, const QMap<QString, QStringList> &changes,
	const QStringList &removeUnsupported, QStringList *rejected)
{
	if (opened.asf) {
		// Only the names the editor changed are written (see asfProperties).
		for (auto change = changes.cbegin(); change != changes.cend(); ++change)
			if (!setAsfProperty(opened.asf->tag(), change.key(), change.value()))
				rejected->append(change.key());
		for (const QString &item : removeUnsupported)
			opened.asf->tag()->removeItem(toTag(item));
		return;
	}
	TagLib::PropertyMap map = tag->properties();
	for (auto change = changes.cbegin(); change != changes.cend(); ++change) {
		if (change.value().isEmpty())
			map.erase(toTag(change.key()));
		else
			map.replace(toTag(change.key()), toTagList(change.value()));
	}
	const TagLib::PropertyMap notStored = tag->setProperties(map);
	for (const auto &[key, values] : notStored)
		rejected->append(fromTag(key));
	TagLib::StringList unsupported;
	for (const QString &item : removeUnsupported)
		unsupported.append(toTag(item));
	tag->removeUnsupportedProperties(unsupported);
}
} // namespace

QString writeProperties(const QString &path, const QMap<QString, QStringList> &changes, const QStringList &removeUnsupported,
	QStringList *rejected, QStringList *dropped)
{
	const OpenFile opened = openFile(path, true);
	if (!opened.reference->file())
		return QStringLiteral("TagLib cannot open the file");
	TagLib::Tag *tag = familyTag(opened);
	if (!tag)
		return QStringLiteral("This audio format does not support writable tags.");
	applyProperties(opened, tag, changes, removeUnsupported, rejected);
	if (!opened.asf)
		*dropped = framesDroppedOnSave(opened);
	return saveFile(opened) ? QString() : QStringLiteral("TagLib could not save the file");
}

// ---- The metadata editor: whole documents ----

FileStamp fileStamp(const QString &path)
{
	const QFileInfo info(path);
	FileStamp stamp;
	if (!info.exists())
		return stamp;
	stamp.size = info.size();
	stamp.modified = info.lastModified(QTimeZone::UTC);
	stamp.changed = info.metadataChangeTime(QTimeZone::UTC);
	return stamp;
}

MetadataDocument readDocument(const QString &path, QString *error)
{
	MetadataDocument document;
	document.path = path;
	const QString name = QFileInfo(path).fileName();
	document.stamp = fileStamp(path);
	const TagReport tags = readTags(path);
	if (!tags.opened) {
		*error = QStringLiteral("Unable to read metadata: %1").arg(name);
		return document;
	}
	document.family = tags.family;
	document.fields = tags.fields;
	document.artwork = tags.artwork;
	if (tags.family == TagFamily::None) {
		document.reason = QStringLiteral("This audio format does not support writable tags.");
	} else {
		const PropertyReport properties = readProperties(path);
		document.properties = properties.properties;
		document.unsupported = properties.unsupported;
		document.droppedOnSave = properties.droppedOnSave;
		if (!QFileInfo(path).isWritable())
			document.reason = QStringLiteral("Some selected audio files are read-only.");
	}
	document.writable = document.reason.isEmpty();
	if (fileStamp(path) != document.stamp)
		*error = QStringLiteral("%1 changed while its metadata was loading. Reopen the editor.").arg(name);
	return document;
}

QString writeDocuments(const QVector<MetadataDocument> &documents, const MetadataChanges &changes, QStringList *saved,
	QStringList *errors)
{
	CoverImage cover;
	if (changes.replaceArtwork) {
		const QString coverError = coverFromBytes(changes.artwork, &cover);
		if (!coverError.isEmpty())
			return coverError;
	}
	const bool propertiesChange = !changes.properties.isEmpty() || !changes.removeUnsupported.isEmpty();
	// Every file is opened and changed in memory first; any problem stops the save before a file is written.
	std::vector<OpenFile> prepared;
	prepared.reserve(documents.size());
	for (const MetadataDocument &document : documents) {
		const QString name = QFileInfo(document.path).fileName();
		if (!document.writable)
			return document.reason;
		if (fileStamp(document.path) != document.stamp)
			return QStringLiteral("%1 changed outside the editor. Reopen metadata before saving.").arg(name);
		OpenFile opened = openFile(document.path, true);
		if (!opened.reference->file())
			return QStringLiteral("Unable to read %1").arg(name);
		TagLib::Tag *tag = familyTag(opened);
		if (!tag)
			return QStringLiteral("This audio format does not support writable tags.");
		// write_metadata's order: the All tags changes, then the fields, which win where both name one tag.
		// Only a save that changes All tags rewrites the family tag through its property map.
		if (propertiesChange) {
			QStringList rejected;
			applyProperties(opened, tag, changes.properties, changes.removeUnsupported, &rejected);
			if (!rejected.isEmpty())
				return QStringLiteral("%1: these tags cannot be stored in this file: %2").arg(name, rejected.join(QStringLiteral(", ")));
		}
		const QString fieldError = applyFields(opened, changes.fields);
		if (!fieldError.isEmpty())
			return QStringLiteral("%1: %2").arg(name, fieldError);
		if (changes.replaceArtwork)
			replaceArtwork(opened, cover);
		prepared.push_back(std::move(opened));
	}
	for (std::size_t index = 0; index < prepared.size(); ++index) {
		const MetadataDocument &document = documents.at(qsizetype(index));
		const QString name = QFileInfo(document.path).fileName();
		if (!saveFile(prepared[index])) {
			errors->append(QStringLiteral("%1: TagLib could not save the file").arg(name));
			continue;
		}
		// Release the file before touching its times; the file goes before the stream it reads.
		prepared[index].reference.reset();
		prepared[index].stream.reset();
		// A save inside the same clock tick would leave the modification time as it was, and whatever keys on it
		// (the library) would miss the change: move it on, as write_metadata does.
		const QDateTime modified = QFileInfo(document.path).lastModified(QTimeZone::UTC);
		if (modified == document.stamp.modified) {
			QFile file(document.path);
			const QDateTime later = std::max(QDateTime::currentDateTimeUtc(), modified.addMSecs(1));
			if (!file.open(QIODevice::ReadWrite) || !file.setFileTime(later, QFileDevice::FileModificationTime))
				errors->append(QStringLiteral("%1: saved, but its modification time could not be moved on").arg(name));
		}
		saved->append(document.path);
	}
	return {};
}
