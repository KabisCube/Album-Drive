// metadata_editor.MetadataEditor's state and work, for the metadata editor window (MetadataEditor.qml): reads every
// track of an album (or one track) on a worker thread (MetadataJob), keeps what the user changes in the Fields, Artwork
// and All tags tabs, and saves only those changes to every file (metadata.write_metadata, ported as writeDocuments).
// The All tags tab lists TagLib's names and values of the tag the app reads (tag_fields.h, PropertyReport) instead of
// mutagen's JSON of every frame, which TagLib has no counterpart for.
#pragma once

#include "tags/tag_fields.h"

#include <QFutureWatcher>
#include <QObject>
#include <QSet>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

#include <atomic>
#include <memory>
#include <optional>

class MetadataSession : public QObject
{
	Q_OBJECT
	QML_ELEMENT
	// A load or a save is running.
	Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
	Q_PROPERTY(bool saving READ saving NOTIFY busyChanged)
	// The documents are read and shown (the tabs are usable).
	Q_PROPERTY(bool loaded READ loaded NOTIFY documentsChanged)
	Q_PROPERTY(int documentCount READ documentCount NOTIFY documentsChanged)
	// Some file cannot be written: the fields are read-only and the edit buttons disabled.
	Q_PROPERTY(bool readOnly READ readOnly NOTIFY documentsChanged)
	// The status line and, after a save that failed for some files, its error details.
	Q_PROPERTY(QString status READ status NOTIFY statusChanged)
	Q_PROPERTY(QString errorDetails READ errorDetails NOTIFY statusChanged)
	// Save is enabled: nothing running, every file writable, and something changed.
	Q_PROPERTY(bool canSave READ canSave NOTIFY canSaveChanged)
	// The Fields tab: [{id, label, multiline, value, mixed}] in metadata.FIELDS' order.
	Q_PROPERTY(QVariantList fieldRows READ fieldRows NOTIFY documentsChanged)
	// The All tags tab's rows: [{key, summary, editable}] sorted by name.
	Q_PROPERTY(QVariantList tagRows READ tagRows NOTIFY tagsChanged)
	// The Artwork tab: the cover shown (a data: URL, empty for none) and the line under it.
	Q_PROPERTY(QString artworkSource READ artworkSource NOTIFY artworkChanged)
	Q_PROPERTY(QString artworkNote READ artworkNote NOTIFY artworkChanged)

public:
	explicit MetadataSession(QObject *parent = nullptr);
	~MetadataSession() override;

	bool busy() const { return m_job != Job::None; }
	bool saving() const { return m_job == Job::Save; }
	bool loaded() const { return !m_documents.isEmpty(); }
	int documentCount() const { return int(m_documents.size()); }
	bool readOnly() const;
	QString status() const { return m_status; }
	QString errorDetails() const { return m_errorDetails; }
	bool canSave() const;
	QVariantList fieldRows() const;
	QVariantList tagRows() const;
	QString artworkSource() const;
	QString artworkNote() const { return m_artworkNote; }

	// Starts reading the files (read_documents).
	Q_INVOKABLE void load(const QStringList &paths);
	// Stops a load that is running; its result is dropped (MetadataEditor.done during a load).
	Q_INVOKABLE void cancel();
	// mark_field: the user changed a field; only changed fields are saved.
	Q_INVOKABLE void setField(const QString &id, const QString &text);
	// The text the tag dialog opens with for a tag (empty name: a new tag): its values as JSON, as TagValueDialog
	// shows a value; a tag whose values differ between tracks opens as "".
	Q_INVOKABLE QString tagValueText(const QString &key) const;
	// Whether the tag's values differ between the tracks (TagValueDialog's original_value is None).
	Q_INVOKABLE bool tagIsMixed(const QString &key) const;
	// TagValueDialog.accept's check of its value: an error to show, or empty when the text is a text or a list of texts.
	Q_INVOKABLE QString tagValueError(const QString &text) const;
	// edit_tag after the dialog is accepted: stores the tag under its (new) name; a renamed tag's old name is removed.
	Q_INVOKABLE void applyTag(const QString &oldKey, const QString &newKey, const QString &text);
	// remove_tag.
	Q_INVOKABLE void removeTag(const QString &key);
	// choose_artwork's check and use of an image file; remove_artwork.
	Q_INVOKABLE void chooseArtwork(const QString &path);
	Q_INVOKABLE void removeArtwork();
	// save: writes the changes to every file on a worker thread.
	Q_INVOKABLE void save();

signals:
	void busyChanged();
	void documentsChanged();
	void statusChanged();
	void canSaveChanged();
	void tagsChanged();
	void artworkChanged();
	// MetadataEditor.saving: these files are about to be written (playback lets go of them).
	void savingStarted(const QStringList &paths);
	// MetadataEditor.saved: at least one file was saved; the album folder's albums need reading again.
	void saved(const QStringList &paths);
	// MetadataEditor.saveFinished: the save is over, whatever happened.
	void saveFinished();
	// Every file was saved: the window closes (accept).
	void completed();
	// A load finished after cancel(): the window can close now (MetadataEditor's pending_result).
	void cancelled();

private:
	enum class Job { None, Load, Save };
	struct LoadResult {
		QVector<MetadataDocument> documents;
		QString error;
	};
	struct SaveResult {
		QString failure;
		QStringList saved;
		QStringList errors;
		QVector<MetadataDocument> documents;
	};

	void setJob(Job job);
	void setStatus(const QString &status, const QString &details = {});
	void loadFinished();
	void saveDone();
	// populate: the fields, tags and artwork from the documents just read.
	void populate();
	// The tags as shown: the documents' values with the pending changes on top (nullopt: differs between tracks).
	QMap<QString, std::optional<QStringList>> shownTags() const;
	void emitCanSave();

	QStringList m_paths;
	QVector<MetadataDocument> m_documents;
	Job m_job = Job::None;
	std::shared_ptr<std::atomic_bool> m_cancel;
	bool m_cancelRequested = false;
	QFutureWatcher<LoadResult> m_loadWatcher;
	QFutureWatcher<SaveResult> m_saveWatcher;
	QString m_status;
	QString m_errorDetails;
	// The shown fields: their text, whether the tracks differ, and which ones the user changed.
	QMap<QString, QString> m_fieldValues;
	QSet<QString> m_mixedFields;
	QSet<QString> m_dirtyFields;
	// native_values and native_changes: a change of nullopt removes the tag.
	QMap<QString, std::optional<QStringList>> m_tagValues;
	QMap<QString, std::optional<QStringList>> m_tagChanges;
	QStringList m_unsupported;
	QStringList m_removedUnsupported;
	// The artwork shown, and the change to save (artwork is not None in Python: replace, or remove when empty).
	QByteArray m_shownArtwork;
	bool m_artworkChanged = false;
	QByteArray m_newArtwork;
	QString m_artworkNote;
	QString m_baseStatus;
};
