// The music folder's sub-folders for the file browser (a tree of folders only), and the conversions QML needs
// between tree rows and paths. Read only.
#pragma once

#include <QFileSystemModel>
#include <QObject>

class FolderBrowser : public QObject
{
	Q_OBJECT
	Q_PROPERTY(QAbstractItemModel *model READ model CONSTANT)
	Q_PROPERTY(QModelIndex rootIndex READ rootIndex NOTIFY rootChanged)
	Q_PROPERTY(QString rootPath READ rootPath NOTIFY rootChanged)
	// Goes up each time a folder's sub-folders finish loading, so rows asking hasSubfolders ask again.
	Q_PROPERTY(int loadedCount READ loadedCount NOTIFY directoryLoaded)

public:
	explicit FolderBrowser(QObject *parent = nullptr);

	QAbstractItemModel *model();
	QModelIndex rootIndex() const;
	QString rootPath() const;

	Q_INVOKABLE void setRootPath(const QString &path);
	Q_INVOKABLE QString pathOf(const QModelIndex &index) const;
	Q_INVOKABLE QModelIndex indexOf(const QString &path) const;
	// FolderBrowser.drawBranches: whether the folder has sub-folders, as far as they are loaded; asking starts
	// loading them. (QFileSystemModel.hasChildren is true for every folder until it is read.)
	Q_INVOKABLE bool hasSubfolders(const QModelIndex &index);
	int loadedCount() const;

signals:
	void rootChanged();
	void directoryLoaded();

private:
	QFileSystemModel m_model;
	QString m_rootPath;
	int m_loadedCount = 0;
};
