#include "folder_browser.h"

#include "library_scan.h"

#include <QDir>

namespace {
// QFileSystemModelSorter's name order (numbers by value, case ignored) for a collation that can't give it: the
// library's natural order (naturalLess), the plain names breaking its ties so the order stays the same each time.
class NaturalFolderOrder : public QSortFilterProxyModel
{
public:
	using QSortFilterProxyModel::QSortFilterProxyModel;

protected:
	bool lessThan(const QModelIndex &left, const QModelIndex &right) const override
	{
		const QString leftName = left.data(QFileSystemModel::FileNameRole).toString();
		const QString rightName = right.data(QFileSystemModel::FileNameRole).toString();
		if (naturalLess(leftName, rightName))
			return true;
		if (naturalLess(rightName, leftName))
			return false;
		return leftName < rightName;
	}
};

// Whether this Qt's collation sorts by numbers and without regard to case; Qt for Android's has no ICU.
constexpr bool kCollationSortsNaturally =
#ifdef Q_OS_ANDROID
	false;
#else
	true;
#endif
}  // namespace

FolderBrowser::FolderBrowser(QObject *parent)
	: QObject(parent)
{
	makeModel();
}

void FolderBrowser::makeModel()
{
	m_model = std::make_unique<QFileSystemModel>();
	m_model->setReadOnly(true);
	m_model->setFilter(QDir::AllDirs | QDir::NoDotAndDotDot);
	connect(m_model.get(), &QFileSystemModel::directoryLoaded, this, [this] {
		++m_loadedCount;
		emit directoryLoaded();
	});
	if (kCollationSortsNaturally)
		return;
	m_sorted = std::make_unique<NaturalFolderOrder>();
	m_sorted->setSourceModel(m_model.get());
	m_sorted->setDynamicSortFilter(true);
	m_sorted->sort(0);
}

QAbstractItemModel *FolderBrowser::shownModel() const
{
	return m_sorted ? static_cast<QAbstractItemModel *>(m_sorted.get()) : m_model.get();
}

QModelIndex FolderBrowser::toShown(const QModelIndex &index) const
{
	return m_sorted ? m_sorted->mapFromSource(index) : index;
}

QModelIndex FolderBrowser::fromShown(const QModelIndex &index) const
{
	return m_sorted ? m_sorted->mapToSource(index) : index;
}

void FolderBrowser::reload()
{
	// The old model goes once the view has the new one (its sorting first, which uses it).
	std::unique_ptr<QFileSystemModel> old = std::move(m_model);
	std::unique_ptr<QSortFilterProxyModel> oldSorted = std::move(m_sorted);
	makeModel();
	if (!m_rootPath.isEmpty())
		m_model->setRootPath(m_rootPath);
	emit modelChanged();
	emit rootChanged();
	if (oldSorted)
		oldSorted.release()->deleteLater();
	old.release()->deleteLater();
}

QAbstractItemModel *FolderBrowser::model()
{
	return shownModel();
}

QModelIndex FolderBrowser::rootIndex() const
{
	return toShown(m_model->index(m_rootPath));
}

QString FolderBrowser::rootPath() const
{
	return m_rootPath;
}

void FolderBrowser::setRootPath(const QString &path)
{
	m_rootPath = QDir::cleanPath(path);
	m_model->setRootPath(m_rootPath);
	emit rootChanged();
}

QString FolderBrowser::pathOf(const QModelIndex &index) const
{
	return m_model->filePath(fromShown(index));
}

QModelIndex FolderBrowser::indexOf(const QString &path) const
{
	return toShown(m_model->index(path));
}

bool FolderBrowser::hasSubfolders(const QModelIndex &index)
{
	const QModelIndex folder = fromShown(index);
	if (!folder.isValid())
		return false;
	if (m_model->canFetchMore(folder))
		m_model->fetchMore(folder);
	return m_model->rowCount(folder) > 0;
}

int FolderBrowser::loadedCount() const
{
	return m_loadedCount;
}
