#include "folder_probe.h"

#include <QFileInfo>
#include <QMetaObject>

#include <mutex>
#include <thread>

struct FolderProbe::Link {
	std::mutex lock;
	FolderProbe *probe = nullptr;
};

FolderProbe::FolderProbe(QObject *parent)
	: QObject(parent)
	, m_link(std::make_shared<Link>())
{
	m_link->probe = this;
}

FolderProbe::~FolderProbe()
{
	// A thread holding the lock is posting its answer; once it lets go, no answer can reach this probe.
	const std::lock_guard<std::mutex> guard(m_link->lock);
	m_link->probe = nullptr;
}

int FolderProbe::check(const QStringList &folders)
{
	const int request = ++m_request;
	emit requestChanged();
	std::thread([link = m_link, folders, request] {
		QString found;
		for (const QString &folder : folders)
			if (QFileInfo(folder).isDir()) {
				found = folder;
				break;
			}
		const std::lock_guard<std::mutex> guard(link->lock);
		// Queued over to the probe's thread; a probe deleted before then drops the posted call.
		if (link->probe != nullptr)
			QMetaObject::invokeMethod(link->probe, [probe = link->probe, request, found] {
				emit probe->answered(request, found);
			}, Qt::QueuedConnection);
	}).detach();
	return request;
}

void FolderProbe::cancel()
{
	++m_request;
	emit requestChanged();
}
