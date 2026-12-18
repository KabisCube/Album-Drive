#include "metadata_session.h"

#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonValue>
#include <QtConcurrent/QtConcurrentRun>

#include <algorithm>

namespace {
// metadata.FIELDS' labels, and which fields get a QPlainTextEdit (comment and lyrics).
struct FieldLabel {
	const char *id;
	const char *label;
};
constexpr FieldLabel kFieldLabels[] = {
	{"title", "Title"},
	{"artist", "Artist"},
	{"albumartist", "Album artist"},
	{"album", "Album"},
	{"date", "Release date"},
	{"originaldate", "Original release date"},
	{"tracknumber", "Track number / total"},
	{"discnumber", "Disc number / total"},
	{"genre", "Genre"},
	{"composer", "Composer"},
	{"conductor", "Conductor"},
	{"lyricist", "Lyricist"},
	{"grouping", "Grouping"},
	{"bpm", "BPM"},
	{"isrc", "ISRC"},
	{"copyright", "Copyright"},
	{"publisher", "Publisher / label"},
	{"comment", "Comment"},
	{"lyrics", "Lyrics"},
};
bool isMultiline(const QString &id)
{
	return id == QLatin1String("comment") || id == QLatin1String("lyrics");
}

// populate_tags: a value's summary is cut to this many characters.
constexpr qsizetype kSummaryLength = 180;
const QString kMixedValues = QStringLiteral("Mixed values — unchanged");
// Tags TagLib can name but not show (its unsupportedData): they can only be removed.
const QString kUnsupportedSummary = QStringLiteral("Not shown — TagLib cannot read this tag; Remove tag removes it");
// The cover pictures' names among those (TagLib reports them as unsupported; seen in the tag test files: ID3 in
// MP3, WAV and AIFF, MP4, WMA): the Artwork tab changes them.
const QString kPictureSummary = QStringLiteral("Cover pictures — change them on the Artwork tab; Remove tag removes them");
bool isPictureTag(const QString &key)
{
	return key == QLatin1String("APIC") || key == QLatin1String("covr") || key == QLatin1String("WM/Picture");
}
const QString kDefaultArtworkNote = QStringLiteral("Embedded artwork is stored in the audio files.");

// One text as JSON (quoted and escaped, non-ASCII kept as it is, as json.dumps with ensure_ascii=False).
QString jsonText(const QString &text)
{
	const QByteArray array = QJsonDocument(QJsonArray{text}).toJson(QJsonDocument::Compact);
	// ["..."] without the brackets.
	return QString::fromUtf8(array.mid(1, array.size() - 2));
}

// json.dumps of a list of texts: compact with ", " between items, or indented by two spaces (indent=2).
QString jsonList(const QStringList &values, bool indented)
{
	if (values.isEmpty())
		return QStringLiteral("[]");
	QStringList items;
	for (const QString &value : values)
		items.append(indented ? QStringLiteral("  ") + jsonText(value) : jsonText(value));
	return indented ? QStringLiteral("[\n") + items.join(QStringLiteral(",\n")) + QStringLiteral("\n]")
		: QLatin1Char('[') + items.join(QStringLiteral(", ")) + QLatin1Char(']');
}

// The tag dialog's text read back: a text or a list of texts. JSON allows a bare value at the top only in a
// container, so the text is read as the only item of a list.
std::optional<QStringList> parseTagValue(const QString &text, QString *error)
{
	QJsonParseError parseError;
	const QJsonDocument document = QJsonDocument::fromJson((QLatin1Char('[') + text + QLatin1Char(']')).toUtf8(), &parseError);
	const QJsonArray wrapper = document.array();
	if (parseError.error != QJsonParseError::NoError || wrapper.size() != 1) {
		if (error)
			*error = parseError.error != QJsonParseError::NoError ? parseError.errorString()
				: QStringLiteral("Enter one JSON value.");
		return std::nullopt;
	}
	const QJsonValue value = wrapper.first();
	if (value.isString())
		return QStringList{value.toString()};
	if (value.isArray()) {
		QStringList values;
		for (const QJsonValue &item : value.toArray()) {
			if (!item.isString()) {
				if (error)
					*error = QStringLiteral("The value must be a text or a list of texts.");
				return std::nullopt;
			}
			values.append(item.toString());
		}
		return values;
	}
	if (error)
		*error = QStringLiteral("The value must be a text or a list of texts.");
	return std::nullopt;
}

QString imageSource(const QByteArray &data)
{
	if (data.isEmpty() || QImage::fromData(data).isNull())
		return {};
	return QStringLiteral("data:image;base64,") + QString::fromLatin1(data.toBase64());
}
} // namespace

MetadataSession::MetadataSession(QObject *parent)
	: QObject(parent)
{
	connect(&m_loadWatcher, &QFutureWatcher<LoadResult>::finished, this, &MetadataSession::loadFinished);
	connect(&m_saveWatcher, &QFutureWatcher<SaveResult>::finished, this, &MetadataSession::saveDone);
	m_status = QStringLiteral("Loading metadata…");
	m_artworkNote = kDefaultArtworkNote;
}

MetadataSession::~MetadataSession()
{
	if (m_cancel)
		*m_cancel = true;
	m_loadWatcher.waitForFinished();
	m_saveWatcher.waitForFinished();
}

void MetadataSession::setJob(Job job)
{
	m_job = job;
	emit busyChanged();
	emitCanSave();
}

void MetadataSession::setStatus(const QString &status, const QString &details)
{
	m_status = status;
	m_errorDetails = details;
	emit statusChanged();
}

void MetadataSession::emitCanSave()
{
	emit canSaveChanged();
}

bool MetadataSession::readOnly() const
{
	return std::any_of(m_documents.cbegin(), m_documents.cend(), [](const MetadataDocument &document) {
		return !document.writable;
	});
}

bool MetadataSession::canSave() const
{
	const bool changed = !m_dirtyFields.isEmpty() || !m_tagChanges.isEmpty() || !m_removedUnsupported.isEmpty()
		|| m_artworkChanged;
	return m_job == Job::None && loaded() && !readOnly() && changed;
}

void MetadataSession::load(const QStringList &paths)
{
	m_paths = paths;
	auto cancel = std::make_shared<std::atomic_bool>(false);
	m_cancel = cancel;
	setJob(Job::Load);
	m_loadWatcher.setFuture(QtConcurrent::run([paths, cancel] {
		LoadResult result;
		for (const QString &path : paths) {
			if (*cancel)
				break;
			QString error;
			MetadataDocument document = readDocument(path, &error);
			if (!error.isEmpty()) {
				result.error = error;
				result.documents.clear();
				break;
			}
			result.documents.append(document);
		}
		return result;
	}));
}

void MetadataSession::cancel()
{
	if (m_job != Job::Load)
		return;
	m_cancelRequested = true;
	*m_cancel = true;
}

void MetadataSession::loadFinished()
{
	const LoadResult result = m_loadWatcher.result();
	setJob(Job::None);
	if (m_cancelRequested) {
		emit cancelled();
		return;
	}
	if (!result.error.isEmpty()) {
		setStatus(result.error);
		return;
	}
	m_documents = result.documents;
	if (m_documents.isEmpty()) {
		setStatus(QStringLiteral("No editable tracks were found."));
		return;
	}
	populate();
}

void MetadataSession::populate()
{
	m_fieldValues.clear();
	m_mixedFields.clear();
	for (const FieldLabel &field : kFieldLabels) {
		const QString id = QString::fromLatin1(field.id);
		const QString first = m_documents.first().fields.value(id);
		const bool mixed = std::any_of(m_documents.cbegin(), m_documents.cend(), [&](const MetadataDocument &document) {
			return document.fields.value(id) != first;
		});
		m_fieldValues.insert(id, mixed ? QString() : first);
		if (mixed)
			m_mixedFields.insert(id);
	}
	m_tagValues.clear();
	m_unsupported.clear();
	for (const MetadataDocument &document : std::as_const(m_documents)) {
		for (auto tag = document.properties.cbegin(); tag != document.properties.cend(); ++tag)
			m_tagValues.insert(tag.key(), std::nullopt);
		for (const QString &item : document.unsupported)
			if (!m_unsupported.contains(item))
				m_unsupported.append(item);
	}
	for (auto tag = m_tagValues.begin(); tag != m_tagValues.end(); ++tag) {
		const std::optional<QStringList> first = m_documents.first().properties.contains(tag.key())
			? std::optional(m_documents.first().properties.value(tag.key())) : std::nullopt;
		const bool same = std::all_of(m_documents.cbegin(), m_documents.cend(), [&](const MetadataDocument &document) {
			const std::optional<QStringList> values = document.properties.contains(tag.key())
				? std::optional(document.properties.value(tag.key())) : std::nullopt;
			return values == first;
		});
		tag.value() = same ? first : std::nullopt;
	}
	m_shownArtwork = m_documents.first().artwork;
	const bool artworkDiffers = std::any_of(m_documents.cbegin(), m_documents.cend(), [this](const MetadataDocument &document) {
		return document.artwork != m_shownArtwork;
	});
	m_artworkNote = artworkDiffers
		? QStringLiteral("Artwork differs between tracks. It will stay unchanged unless you replace or remove it.")
		: kDefaultArtworkNote;
	QStringList reasons;
	QStringList dropped;
	for (const MetadataDocument &document : std::as_const(m_documents)) {
		if (!document.writable && !reasons.contains(document.reason))
			reasons.append(document.reason);
		for (const QString &item : document.droppedOnSave)
			dropped.append(QStringLiteral("%1: %2").arg(QFileInfo(document.path).fileName(), item));
	}
	reasons.sort();
	QString status = reasons.isEmpty() ? QStringLiteral("Only edited values will be saved.") : reasons.join(QLatin1Char('\n'));
	// Not in the Python app: what any save of these files cannot keep (TagLib's ID3v2.4 save), so nothing is lost
	// without the user being told first.
	if (!dropped.isEmpty())
		status += QStringLiteral("\nSaving will leave out tags this tag version cannot hold:\n") + dropped.join(QLatin1Char('\n'));
	emit documentsChanged();
	emit tagsChanged();
	emit artworkChanged();
	setStatus(status);
	emitCanSave();
}

QVariantList MetadataSession::fieldRows() const
{
	QVariantList rows;
	for (const FieldLabel &field : kFieldLabels) {
		const QString id = QString::fromLatin1(field.id);
		rows.append(QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("label"), QString::fromLatin1(field.label)},
			{QStringLiteral("multiline"), isMultiline(id)}, {QStringLiteral("value"), m_fieldValues.value(id)},
			{QStringLiteral("mixed"), m_mixedFields.contains(id)}});
	}
	return rows;
}

void MetadataSession::setField(const QString &id, const QString &text)
{
	if (!loaded() || (m_fieldValues.value(id) == text && !m_dirtyFields.contains(id)))
		return;
	m_fieldValues.insert(id, text);
	m_dirtyFields.insert(id);
	emitCanSave();
}

QMap<QString, std::optional<QStringList>> MetadataSession::shownTags() const
{
	QMap<QString, std::optional<QStringList>> shown = m_tagValues;
	for (auto change = m_tagChanges.cbegin(); change != m_tagChanges.cend(); ++change) {
		if (change.value())
			shown.insert(change.key(), change.value());
		else
			shown.remove(change.key());
	}
	return shown;
}

QVariantList MetadataSession::tagRows() const
{
	QVariantList rows;
	const QMap<QString, std::optional<QStringList>> shown = shownTags();
	for (auto tag = shown.cbegin(); tag != shown.cend(); ++tag) {
		const QString summary = tag.value() ? jsonList(*tag.value(), false).left(kSummaryLength) : kMixedValues;
		rows.append(QVariantMap{{QStringLiteral("key"), tag.key()}, {QStringLiteral("summary"), summary},
			{QStringLiteral("editable"), true}});
	}
	for (const QString &item : m_unsupported) {
		if (m_removedUnsupported.contains(item))
			continue;
		rows.append(QVariantMap{{QStringLiteral("key"), item},
			{QStringLiteral("summary"), isPictureTag(item) ? kPictureSummary : kUnsupportedSummary},
			{QStringLiteral("editable"), false}});
	}
	std::stable_sort(rows.begin(), rows.end(), [](const QVariant &first, const QVariant &second) {
		return first.toMap().value(QStringLiteral("key")).toString() < second.toMap().value(QStringLiteral("key")).toString();
	});
	return rows;
}

QString MetadataSession::tagValueText(const QString &key) const
{
	const QMap<QString, std::optional<QStringList>> shown = shownTags();
	if (key.isEmpty() || !shown.contains(key) || !shown.value(key))
		return QStringLiteral("\"\"");
	return jsonList(*shown.value(key), true);
}

bool MetadataSession::tagIsMixed(const QString &key) const
{
	const QMap<QString, std::optional<QStringList>> shown = shownTags();
	return shown.contains(key) && !shown.value(key);
}

QString MetadataSession::tagValueError(const QString &text) const
{
	QString error;
	parseTagValue(text, &error);
	return error;
}

void MetadataSession::applyTag(const QString &oldKey, const QString &newKey, const QString &text)
{
	const std::optional<QStringList> values = parseTagValue(text, nullptr);
	const QString key = newKey.trimmed();
	if (!values || key.isEmpty())
		return;
	if (!oldKey.isEmpty() && oldKey != key)
		m_tagChanges.insert(oldKey, std::nullopt);
	m_tagChanges.insert(key, values);
	emit tagsChanged();
	emitCanSave();
}

void MetadataSession::removeTag(const QString &key)
{
	if (m_unsupported.contains(key)) {
		if (!m_removedUnsupported.contains(key))
			m_removedUnsupported.append(key);
	} else {
		m_tagChanges.insert(key, std::nullopt);
	}
	emit tagsChanged();
	emitCanSave();
}

QString MetadataSession::artworkSource() const
{
	return imageSource(m_shownArtwork);
}

void MetadataSession::chooseArtwork(const QString &path)
{
	QFile file(path);
	if (!file.open(QIODevice::ReadOnly)) {
		setStatus(file.errorString());
		return;
	}
	const QByteArray data = file.readAll();
	if (QImage::fromData(data).isNull()) {
		setStatus(QStringLiteral("This file is not a readable image."));
		return;
	}
	m_artworkChanged = true;
	m_newArtwork = data;
	m_shownArtwork = data;
	m_artworkNote = QStringLiteral("This front cover will be embedded in every selected track.");
	emit artworkChanged();
	emitCanSave();
}

void MetadataSession::removeArtwork()
{
	m_artworkChanged = true;
	m_newArtwork.clear();
	m_shownArtwork.clear();
	m_artworkNote = QStringLiteral("All embedded artwork will be removed from the selected tracks.");
	emit artworkChanged();
	emitCanSave();
}

void MetadataSession::save()
{
	if (!canSave())
		return;
	MetadataChanges changes;
	for (const QString &id : std::as_const(m_dirtyFields))
		changes.fields.insert(id, m_fieldValues.value(id));
	for (auto change = m_tagChanges.cbegin(); change != m_tagChanges.cend(); ++change)
		changes.properties.insert(change.key(), change.value().value_or(QStringList()));
	changes.removeUnsupported = m_removedUnsupported;
	changes.replaceArtwork = m_artworkChanged;
	changes.artwork = m_newArtwork;
	setStatus(QStringLiteral("Saving metadata to %1 files…").arg(m_documents.size()));
	QStringList paths;
	for (const MetadataDocument &document : std::as_const(m_documents))
		paths.append(document.path);
	emit savingStarted(paths);
	setJob(Job::Save);
	const QVector<MetadataDocument> documents = m_documents;
	const QStringList trackPaths = m_paths;
	m_saveWatcher.setFuture(QtConcurrent::run([documents, changes, trackPaths] {
		SaveResult result;
		result.failure = writeDocuments(documents, changes, &result.saved, &result.errors);
		result.documents = documents;
		if (!result.errors.isEmpty()) {
			result.documents.clear();
			for (const QString &path : trackPaths) {
				QString error;
				result.documents.append(readDocument(path, &error));
				if (!error.isEmpty())
					result.errors.append(error);
			}
		}
		return result;
	}));
}

void MetadataSession::saveDone()
{
	const SaveResult result = m_saveWatcher.result();
	setJob(Job::None);
	if (!result.failure.isEmpty()) {
		setStatus(result.failure);
		emit saveFinished();
		return;
	}
	if (!result.saved.isEmpty())
		emit saved(result.saved);
	emit saveFinished();
	if (result.errors.isEmpty()) {
		emit completed();
		return;
	}
	m_documents = result.documents;
	setStatus(QStringLiteral("Saved %1 of %2 files.").arg(result.saved.size()).arg(m_paths.size()),
		result.errors.join(QLatin1Char('\n')));
	emit documentsChanged();
	emitCanSave();
}
