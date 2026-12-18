// The file browser's folder-name search (folder_search.FolderSearch and FolderIndexer): every folder under the
// music folder, indexed once in the background, and the ones whose names hold the typed text, with the folders
// above them kept so they can show. The tree's rows, what is open and where it scrolls, stay with the QML view.
#pragma once

#include <QList>
#include <QObject>
#include <QSet>
#include <QStringList>
#include <QTimer>

#include <atomic>
#include <memory>

class QThread;

class FolderSearch : public QObject
{
	Q_OBJECT
	// The typed text. Searching waits a moment after each change (SEARCH_DELAY_MS) and runs once the index is in.
	Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY queryChanged)
	// Whether anything but spaces is typed.
	Q_PROPERTY(bool active READ active NOTIFY activeChanged)
	// The folder the index covers: the browser's root.
	Q_PROPERTY(QString rootPath READ rootPath WRITE setRootPath NOTIFY rootPathChanged)
	// Goes up with each new set of matches, so bindings that ask isMatch or isKept ask again.
	Q_PROPERTY(int revision READ revision NOTIFY matchesChanged)

public:
	explicit FolderSearch(QObject *parent = nullptr);
	~FolderSearch() override;

	QString query() const;
	void setQuery(const QString &text);
	bool active() const;
	QString rootPath() const;
	void setRootPath(const QString &path);
	int revision() const;

	Q_INVOKABLE bool isMatch(const QString &path) const;
	// A match, or a folder above one.
	Q_INVOKABLE bool isKept(const QString &path) const;
	// The kept folders that are not matches themselves, shortest path first: the ones apply opens.
	Q_INVOKABLE QStringList openedPaths() const;
	// The match first in case-folded order, which the view scrolls to; empty when there are none.
	Q_INVOKABLE QString firstMatch() const;
	// Whether the text holds the query, as search_matches compares a folder's name: case folded, the query's ends
	// trimmed; an empty query matches everything. The right-click menus' searches of albums, tracks and settings use
	// it too.
	Q_INVOKABLE static bool textMatches(const QString &text, const QString &query);
	// FolderSearch.invalidate: the folders changed, so the next search indexes them again.
	Q_INVOKABLE void invalidate();

signals:
	void queryChanged();
	void activeChanged();
	void rootPathChanged();
	// New matches are in (FolderSearch.apply): the view opens the kept folders and hides the rest.
	void matchesChanged();
	// The text is cleared (FolderSearch.clear): the view shows every folder again.
	void cleared();

private:
	void run();
	void startIndexing();
	void indexReady(const QString &root, const QStringList &paths);
	void apply(const QStringList &matches);
	void clearMatches();

	QString m_query;
	QString m_rootPath;
	QString m_indexRoot;
	QStringList m_indexPaths;
	bool m_indexed = false;
	QSet<QString> m_matches;
	QSet<QString> m_kept;
	QString m_firstMatch;
	int m_revision = 0;
	QTimer m_delay;
	// The newest indexer and the flag that tells it to stop (QThread.requestInterruption); older ones told to stop
	// may still be finishing, and are all waited for on the way out.
	QThread *m_indexer = nullptr;
	QString m_indexerRoot;
	std::shared_ptr<std::atomic_bool> m_indexerStop;
	QList<QThread *> m_runningIndexers;
};
