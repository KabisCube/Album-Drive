#include "folder_browser.h"

#include <QDir>

FolderBrowser::FolderBrowser(QObject *parent)
	: QObject(parent)
{
	m_model.setReadOnly(true);
	m_model.setFilter(QDir::AllDirs | QDir::NoDotAndDotDot);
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
