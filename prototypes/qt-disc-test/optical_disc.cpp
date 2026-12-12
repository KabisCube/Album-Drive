#include "optical_disc.h"

#include <QCryptographicHash>
#include <QSaveFile>
#include <QtEndian>

#include <winioctl.h>
#include <ntddcdrm.h>

namespace {

// CD layout
constexpr int bytesPerAudioSector = 2352;
constexpr int bytesPerDataSector = 2048;
constexpr int framesPerSecond = 75;
constexpr int secondsPerMinute = 60;
constexpr int leadInSectors = 150;
constexpr UCHAR dataTrackControlBit = 4;
constexpr int lastPossibleTrack = 99;
constexpr int tocHeaderBytes = 4;
constexpr int sectorsPerRead = 16;

// WAV layout
constexpr quint16 channelCount = 2;
constexpr quint16 bitsPerSample = 16;
constexpr quint32 sampleRate = 44100;
constexpr quint16 pcmFormat = 1;
constexpr quint32 formatChunkBytes = 16;
constexpr quint32 headerBytesAfterRiffSize = 36;

constexpr int driveLetterCount = 26;
constexpr DWORD labelCapacity = MAX_PATH + 1;

int sectorOf(const TRACK_DATA &entry)
{
	const int minutes = entry.Address[1];
	const int seconds = entry.Address[2];
	const int frames = entry.Address[3];
	return (minutes * secondsPerMinute + seconds) * framesPerSecond + frames - leadInSectors;
}

template <typename Number>
void appendLittleEndian(QByteArray &bytes, Number value)
{
	const Number stored = qToLittleEndian(value);
	bytes.append(reinterpret_cast<const char *>(&stored), sizeof(stored));
}

QByteArray waveHeader(quint32 audioBytes)
{
	const quint16 blockAlign = channelCount * bitsPerSample / 8;
	QByteArray header;
	header.append("RIFF");
	appendLittleEndian<quint32>(header, headerBytesAfterRiffSize + audioBytes);
	header.append("WAVEfmt ");
	appendLittleEndian<quint32>(header, formatChunkBytes);
	appendLittleEndian<quint16>(header, pcmFormat);
	appendLittleEndian<quint16>(header, channelCount);
	appendLittleEndian<quint32>(header, sampleRate);
	appendLittleEndian<quint32>(header, sampleRate * blockAlign);
	appendLittleEndian<quint16>(header, blockAlign);
	appendLittleEndian<quint16>(header, bitsPerSample);
	header.append("data");
	appendLittleEndian<quint32>(header, audioBytes);
	return header;
}

}

DiscDevice::DiscDevice(const QString &root)
{
	const QString devicePath = QStringLiteral("\\\\.\\") + root.left(2);
	m_handle = CreateFileW(reinterpret_cast<LPCWSTR>(devicePath.utf16()), GENERIC_READ,
		FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, 0, nullptr);
	if (m_handle == INVALID_HANDLE_VALUE)
		rememberSystemError(QStringLiteral("open ") + devicePath);
}

DiscDevice::~DiscDevice()
{
	if (m_handle != INVALID_HANDLE_VALUE)
		CloseHandle(m_handle);
}

bool DiscDevice::isOpen() const
{
	return m_handle != INVALID_HANDLE_VALUE;
}

QString DiscDevice::error() const
{
	return m_error;
}

void DiscDevice::rememberSystemError(const QString &action)
{
	m_error = action + QStringLiteral(": ") + qt_error_string(int(GetLastError()));
}

bool DiscDevice::control(DWORD code, void *request, DWORD requestSize, void *output, DWORD outputSize, DWORD &received)
{
	received = 0;
	if (!DeviceIoControl(m_handle, code, request, requestSize, output, outputSize, &received, nullptr)) {
		rememberSystemError(QStringLiteral("DeviceIoControl 0x%1").arg(code, 0, 16));
		return false;
	}
	return true;
}

bool DiscDevice::readTableOfContents(QString &identity, QList<AudioTrack> &audio)
{
	CDROM_TOC toc = {};
	DWORD received = 0;
	if (!control(IOCTL_CDROM_READ_TOC, nullptr, 0, &toc, sizeof(toc), received))
		return false;
	const int first = toc.FirstTrack;
	const int last = toc.LastTrack;
	const int entryCount = last - first + 2;
	const DWORD neededBytes = tocHeaderBytes + entryCount * sizeof(TRACK_DATA);
	if (received < tocHeaderBytes || first < 1 || first > last || last > lastPossibleTrack || received < neededBytes) {
		m_error = QStringLiteral("Invalid CD table of contents");
		return false;
	}
	const QByteArray canonical(reinterpret_cast<const char *>(&toc), int(neededBytes));
	identity = QString::fromLatin1(QCryptographicHash::hash(canonical, QCryptographicHash::Sha256).toHex());
	audio.clear();
	for (int index = 0; index + 1 < entryCount; ++index) {
		const TRACK_DATA &entry = toc.TrackData[index];
		const int start = sectorOf(entry);
		const int end = sectorOf(toc.TrackData[index + 1]);
		if (!(entry.Control & dataTrackControlBit) && start >= 0 && end > start)
			audio.append({entry.TrackNumber, start, end - start});
	}
	return true;
}

QByteArray DiscDevice::readAudio(int startSector, int sectorCount)
{
	RAW_READ_INFO request = {};
	request.DiskOffset.QuadPart = LONGLONG(startSector) * bytesPerDataSector;
	request.SectorCount = ULONG(sectorCount);
	request.TrackMode = CDDA;
	QByteArray audio(sectorCount * bytesPerAudioSector, Qt::Uninitialized);
	DWORD received = 0;
	if (!control(IOCTL_CDROM_RAW_READ, &request, sizeof(request), audio.data(), DWORD(audio.size()), received))
		return {};
	if (received != DWORD(audio.size())) {
		m_error = QStringLiteral("The CD drive returned incomplete audio. Check the disc and try again.");
		return {};
	}
	return audio;
}

bool DiscDevice::eject()
{
	PREVENT_MEDIA_REMOVAL allowRemoval = {};
	allowRemoval.PreventMediaRemoval = FALSE;
	DWORD received = 0;
	return control(IOCTL_STORAGE_MEDIA_REMOVAL, &allowRemoval, sizeof(allowRemoval), nullptr, 0, received)
		&& control(IOCTL_STORAGE_EJECT_MEDIA, nullptr, 0, nullptr, 0, received);
}

QList<Disc> discoverDiscs()
{
	QList<Disc> discs;
	DWORD oldErrorMode = 0;
	SetThreadErrorMode(SEM_FAILCRITICALERRORS, &oldErrorMode);
	const DWORD drives = GetLogicalDrives();
	for (int index = 0; index < driveLetterCount; ++index) {
		const QString root = QChar(u'A' + index) + QStringLiteral(":\\");
		const auto rootName = reinterpret_cast<LPCWSTR>(root.utf16());
		if (!(drives & (1u << index)) || GetDriveTypeW(rootName) != DRIVE_CDROM)
			continue;
		wchar_t label[labelCapacity] = {};
		DWORD serial = 0;
		const bool mounted = GetVolumeInformationW(rootName, label, labelCapacity, &serial, nullptr, nullptr, nullptr, 0);
		Disc disc;
		disc.root = root;
		DiscDevice device(root);
		if (!device.isOpen() || !device.readTableOfContents(disc.identity, disc.audio)) {
			if (!mounted)
				continue;
			disc.identity = QStringLiteral("volume-%1").arg(serial, 0, 16);
			disc.audio.clear();
		}
		disc.title = QString::fromWCharArray(label).trimmed();
		if (disc.title.isEmpty())
			disc.title = disc.audio.isEmpty() ? QStringLiteral("Disc") : QStringLiteral("Audio CD");
		discs.append(disc);
	}
	SetThreadErrorMode(oldErrorMode, nullptr);
	return discs;
}

QString saveTrackAsWave(const Disc &disc, const AudioTrack &track, const QString &target)
{
	DiscDevice device(disc.root);
	if (!device.isOpen())
		return device.error();
	QString identity;
	QList<AudioTrack> audio;
	if (!device.readTableOfContents(identity, audio))
		return device.error();
	if (identity != disc.identity)
		return QStringLiteral("The disc has changed. Select the inserted CD again.");
	QSaveFile file(target);
	if (!file.open(QIODevice::WriteOnly))
		return file.errorString();
	file.write(waveHeader(quint32(track.sectorCount) * bytesPerAudioSector));
	for (int done = 0; done < track.sectorCount; done += sectorsPerRead) {
		const int count = std::min(sectorsPerRead, track.sectorCount - done);
		const QByteArray samples = device.readAudio(track.startSector + done, count);
		if (samples.isEmpty()) {
			file.cancelWriting();
			return device.error();
		}
		file.write(samples);
	}
	if (!file.commit())
		return file.errorString();
	return {};
}
