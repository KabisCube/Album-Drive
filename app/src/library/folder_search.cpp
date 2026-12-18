#include "folder_search.h"

#include <QDir>
#include <QDirIterator>
#include <QThread>

#include <algorithm>

namespace {
// folder_search: SEARCH_DELAY_MS and SEARCH_MATCH_LIMIT.
constexpr int kSearchDelayMs = 220;
constexpr qsizetype kSearchMatchLimit = 400;

QString browserPath(const QString &path)
{
	return QDir::fromNativeSeparators(QDir::cleanPath(path));
}

// FolderIndexer.run: every folder under the root, depth first, each folder's entries in the order the system lists
// them (os.scandir; QDir::Unsorted). Links to folders count as folders and are followed (DirEntry.is_dir), and hidden
// folders are listed too. A folder that can't be read is skipped.
QStringList indexFolders(const QString &root, const std::atomic_bool &stop)
{
	QStringList found;
	QStringList pending{root};
	while (!pending.isEmpty()) {
		if (stop.load())
			return {};
		const QString directory = pending.takeLast();
		QDirIterator entries(directory, QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
		while (entries.hasNext()) {
			const QString path = browserPath(entries.next());
			found.append(path);
			pending.append(path);
		}
	}
	return found;
}

// The folder's name: the path after its last slash.
QStringView folderName(const QString &path)
{
	const qsizetype slash = path.lastIndexOf(QLatin1Char('/'));
	return QStringView(path).mid(slash + 1);
}

// search_matches: the folders whose names hold the text, case folded (str.casefold; Qt's folding is the simple
// one, so a few letters that fold to two, such as ß, fold differently), the text's ends trimmed; at most
// SEARCH_MATCH_LIMIT of them, in the index's order.
QStringList searchMatches(const QStringList &paths, const QString &query)
{
	const QString needle = query.toCaseFolded().trimmed();
	QStringList matches;
	if (needle.isEmpty())
		return matches;
	for (const QString &path : paths) {
		if (folderName(path).toString().toCaseFolded().contains(needle)) {
			matches.append(path);
			if (matches.size() >= kSearchMatchLimit)
				break;
		}
	}
	return matches;
}

QString parentOf(const QString &path)
{
	return path.left(std::max<qsizetype>(0, path.lastIndexOf(QLatin1Char('/'))));
}
}  // namespace

FolderSearch::FolderSearch(QObject *parent)
	: QObject(parent)
{
	m_delay.setSingleShot(true);
	m_delay.setInterval(kSearchDelayMs);
	connect(&m_delay, &QTimer::timeout, this, &FolderSearch::run);
}

FolderSearch::~FolderSearch()
{
	// FolderSearch.shutdown
	if (m_indexerStop)
		m_indexerStop->store(true);
	for (QThread *indexer : std::as_const(m_runningIndexers)) {
		indexer->wait();
		delete indexer;
	}
}

QString FolderSearch::query() const
{
	return m_query;
}

bool FolderSearch::active() const
{
	return !m_query.trimmed().isEmpty();
}

QString FolderSearch::rootPath() const
{
	return m_rootPath;
}

void FolderSearch::setRootPath(const QString &path)
{
	const QString cleaned = browserPath(path);
	if (cleaned == m_rootPath)
		return;
	m_rootPath = cleaned;
	emit rootPathChanged();
}

int FolderSearch::revision() const
{
	return m_revision;
}

// FolderSearch.set_query
void FolderSearch::setQuery(const QString &text)
{
	if (text == m_query)
		return;
	const bool wasActive = active();
	m_query = text;
	emit queryChanged();
	if (active() != wasActive)
		emit activeChanged();
	if (!active()) {
		m_delay.stop();
		clearMatches();
		return;
	}
	m_delay.start();
}

// FolderSearch.run: with an index of the current root, match at once; otherwise index first.
void FolderSearch::run()
{
	if (m_rootPath.isEmpty() || !active())
		return;
	if (!m_indexed || m_indexRoot != m_rootPath) {
		if (m_indexer == nullptr || m_indexerRoot != m_rootPath)
			startIndexing();
		return;
	}
	apply(searchMatches(m_indexPaths, m_query));
}

void FolderSearch::startIndexing()
{
	if (m_indexer != nullptr)
		m_indexerStop->store(true);
	const QString root = m_rootPath;
	auto stop = std::make_shared<std::atomic_bool>(false);
	m_indexerStop = stop;
	m_indexerRoot = root;
	QThread *indexer = QThread::create([this, root, stop] {
		QStringList paths = indexFolders(root, *stop);
		if (stop->load())
			return;
		QMetaObject::invokeMethod(this, [this, root, paths = std::move(paths)] { indexReady(root, paths); },
			Qt::QueuedConnection);
	});
	m_indexer = indexer;
	m_runningIndexers.append(indexer);
	connect(indexer, &QThread::finished, this, [this, indexer] {
		if (m_indexer == indexer)
			m_indexer = nullptr;
		m_runningIndexers.removeOne(indexer);
		indexer->deleteLater();
	});
	indexer->start(QThread::LowPriority);
}

// FolderSearch.index_ready
void FolderSearch::indexReady(const QString &root, const QStringList &paths)
{
	m_indexRoot = root;
	m_indexPaths = paths;
	m_indexed = true;
	if (active() && root == m_rootPath)
		apply(searchMatches(paths, m_query));
}

void FolderSearch::invalidate()
{
	m_indexRoot.clear();
	m_indexPaths.clear();
	m_indexed = false;
}

// FolderSearch.apply: the matches and every folder between them and the root.
void FolderSearch::apply(const QStringList &matches)
{
	m_matches = QSet<QString>(matches.cbegin(), matches.cend());
	m_kept = m_matches;
	for (const QString &path : matches) {
		QString parent = parentOf(path);
		while (parent.size() > m_rootPath.size() && !m_kept.contains(parent)) {
			m_kept.insert(parent);
			parent = parentOf(parent);
		}
	}
	QStringList sorted = matches;
	std::sort(sorted.begin(), sorted.end(), [](const QString &left, const QString &right) {
		return left.toCaseFolded() < right.toCaseFolded();
	});
	m_firstMatch = sorted.isEmpty() ? QString() : sorted.first();
	++m_revision;
	emit matchesChanged();
}

// FolderSearch.clear
void FolderSearch::clearMatches()
{
	m_matches.clear();
	m_kept.clear();
	m_firstMatch.clear();
	++m_revision;
	emit cleared();
}

bool FolderSearch::textMatches(const QString &text, const QString &query)
{
	const QString needle = query.toCaseFolded().trimmed();
	return needle.isEmpty() || text.toCaseFolded().contains(needle);
}

bool FolderSearch::isMatch(const QString &path) const
{
	return m_matches.contains(path);
}

bool FolderSearch::isKept(const QString &path) const
{
	return m_kept.contains(path);
}

QStringList FolderSearch::openedPaths() const
{
	QStringList opened;
	for (const QString &path : m_kept) {
		if (!m_matches.contains(path))
			opened.append(path);
	}
	std::stable_sort(opened.begin(), opened.end(), [](const QString &left, const QString &right) {
		return left.size() < right.size();
	});
	return opened;
}

QString FolderSearch::firstMatch() const
{
	return m_firstMatch;
}
