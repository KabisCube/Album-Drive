// The music folder's sub-folders for the file browser (a tree of folders only), and the conversions QML needs
// between tree rows and paths. Read only.
#pragma once

#include <QFileSystemModel>
#include <QObject>
#include <QSortFilterProxyModel>

#include <memory>

class FolderBrowser : public QObject
{
	Q_OBJECT
	Q_PROPERTY(QAbstractItemModel *model READ model NOTIFY modelChanged)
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
	// Every folder read again from the start (QFileSystemModel keeps what it read, even a folder it could not read
	// yet: Android's file access granted while the app runs).
	Q_INVOKABLE void reload();
	int loadedCount() const;

signals:
	void modelChanged();
	void rootChanged();
	void directoryLoaded();

private:
	void makeModel();
	// What the view is given, and the model's indexes to and from it.
	QAbstractItemModel *shownModel() const;
	QModelIndex toShown(const QModelIndex &index) const;
	QModelIndex fromShown(const QModelIndex &index) const;

	std::unique_ptr<QFileSystemModel> m_model;
	// Where Qt's collation can't sort without regard to case or by numbers (Android has no ICU: its POSIX collation
	// warns "Case insensitive sorting unsupported" and sorts by code point), the folders are sorted here instead, as
	// QFileSystemModel's own sort does elsewhere (a QCollator in numeric mode, case insensitive). Null elsewhere.
	std::unique_ptr<QSortFilterProxyModel> m_sorted;
	QString m_rootPath;
	int m_loadedCount = 0;
};
