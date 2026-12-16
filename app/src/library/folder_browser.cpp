#include "folder_browser.h"

#include <QDir>

FolderBrowser::FolderBrowser(QObject *parent)
	: QObject(parent)
{
	m_model.setReadOnly(true);
	m_model.setFilter(QDir::AllDirs | QDir::NoDotAndDotDot);
	connect(&m_model, &QFileSystemModel::directoryLoaded, this, [this] {
		++m_loadedCount;
		emit directoryLoaded();
	});
}

QAbstractItemModel *FolderBrowser::model()
{
	return &m_model;
}

QModelIndex FolderBrowser::rootIndex() const
{
	return m_model.index(m_rootPath);
}

QString FolderBrowser::rootPath() const
{
	return m_rootPath;
}

void FolderBrowser::setRootPath(const QString &path)
{
	m_rootPath = QDir::cleanPath(path);
	m_model.setRootPath(m_rootPath);
	emit rootChanged();
}

QString FolderBrowser::pathOf(const QModelIndex &index) const
{
	return m_model.filePath(index);
}

QModelIndex FolderBrowser::indexOf(const QString &path) const
{
	return m_model.index(path);
}

bool FolderBrowser::hasSubfolders(const QModelIndex &index)
{
	if (!index.isValid())
		return false;
	if (m_model.canFetchMore(index))
		m_model.fetchMore(index);
	return m_model.rowCount(index) > 0;
}

int FolderBrowser::loadedCount() const
{
	return m_loadedCount;
}
