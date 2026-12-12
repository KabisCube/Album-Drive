#pragma once

#include <QList>
#include <QString>

#include <windows.h>

struct AudioTrack {
	int number = 0;
	int startSector = 0;
	int sectorCount = 0;
};

struct Disc {
	QString root;
	QString title;
	QString identity;
	QList<AudioTrack> audio;
};

class DiscDevice
{
public:
	explicit DiscDevice(const QString &root);
	~DiscDevice();
	DiscDevice(const DiscDevice &) = delete;
	DiscDevice &operator=(const DiscDevice &) = delete;

	bool isOpen() const;
	QString error() const;
	bool readTableOfContents(QString &identity, QList<AudioTrack> &audio);
	QByteArray readAudio(int startSector, int sectorCount);
	bool eject();

private:
	bool control(DWORD code, void *request, DWORD requestSize, void *output, DWORD outputSize, DWORD &received);
	void rememberSystemError(const QString &action);

	HANDLE m_handle = INVALID_HANDLE_VALUE;
	QString m_error;
};

QList<Disc> discoverDiscs();
QString saveTrackAsWave(const Disc &disc, const AudioTrack &track, const QString &target);
