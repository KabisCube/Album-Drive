// folder_probe.FolderProbe: whether folders can be reached, without freezing the window. A music folder on a network
// share that is asleep or offline can take up to a minute to answer even "is this a folder?"; that wait happens on a
// detached thread the app never waits for, so neither the window nor quitting is held up by a share that won't answer.
#pragma once

#include <QObject>
#include <QStringList>

#include <memory>

class FolderProbe : public QObject
{
	Q_OBJECT
	Q_PROPERTY(int request READ request NOTIFY requestChanged)

public:
	explicit FolderProbe(QObject *parent = nullptr);
	~FolderProbe() override;

	int request() const { return m_request; }
	// Looks for the first of these folders that exists; the answer arrives later through answered. Returns the
	// request's number.
	Q_INVOKABLE int check(const QStringList &folders);
	// Ignores any answer still on its way.
	Q_INVOKABLE void cancel();

signals:
	void requestChanged();
	// The request's number and the first reachable folder, or an empty string when none answered.
	void answered(int request, const QString &found);

private:
	struct Link;
	int m_request = 0;
	// Shared with the threads: cleared as the probe goes, so a late answer finds no one to tell.
	std::shared_ptr<Link> m_link;
};
