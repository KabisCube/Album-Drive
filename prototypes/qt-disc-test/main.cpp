#include "optical_disc.h"

#include <QAudioOutput>
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QMediaPlayer>
#include <QThread>
#include <QUrl>

#include <cstdio>

namespace {

constexpr int playSeconds = 2;
constexpr int waitStepMilliseconds = 20;
constexpr int loadTimeoutMilliseconds = 10000;
constexpr int sectorsPerSecond = 75;

void print(const QString &text)
{
	std::printf("%s\n", text.toUtf8().constData());
	std::fflush(stdout);
}

template <typename Condition>
bool waitUntil(Condition done, int timeoutMilliseconds)
{
	QElapsedTimer timer;
	timer.start();
	while (!done()) {
		if (timer.elapsed() > timeoutMilliseconds)
			return false;
		QCoreApplication::processEvents();
		QThread::msleep(waitStepMilliseconds);
	}
	return true;
}

const Disc *findAudioDisc(const QList<Disc> &discs)
{
	for (const Disc &disc : discs) {
		if (!disc.audio.isEmpty())
			return &disc;
	}
	return nullptr;
}

int listDiscs()
{
	const QList<Disc> discs = discoverDiscs();
	for (const Disc &disc : discs) {
		print(QStringLiteral("disc %1 title=%2 identity=%3 tracks=%4")
			.arg(disc.root, disc.title, disc.identity).arg(disc.audio.size()));
		for (const AudioTrack &track : disc.audio)
			print(QStringLiteral("track %1 start=%2 sectors=%3").arg(track.number).arg(track.startSector).arg(track.sectorCount));
	}
	return 0;
}

int readTrack(int number, const QString &target)
{
	const QList<Disc> discs = discoverDiscs();
	const Disc *disc = findAudioDisc(discs);
	if (!disc) {
		print(QStringLiteral("FAIL no audio CD found"));
		return 1;
	}
	for (const AudioTrack &track : disc->audio) {
		if (track.number != number)
			continue;
		QElapsedTimer timer;
		timer.start();
		const QString error = saveTrackAsWave(*disc, track, target);
		if (!error.isEmpty()) {
			print(QStringLiteral("FAIL %1").arg(error));
			return 1;
		}
		const double seconds = timer.elapsed() / 1000.0;
		const double trackSeconds = double(track.sectorCount) / sectorsPerSecond;
		print(QStringLiteral("read track %1 (%2 s of audio) in %3 s, %4x speed")
			.arg(number).arg(trackSeconds, 0, 'f', 1).arg(seconds, 0, 'f', 1).arg(trackSeconds / seconds, 0, 'f', 1));
		return 0;
	}
	print(QStringLiteral("FAIL no track %1").arg(number));
	return 1;
}

int playFile(const QString &path)
{
	QMediaPlayer player;
	QAudioOutput output;
	output.setMuted(true);
	player.setAudioOutput(&output);
	player.setSource(QUrl::fromLocalFile(path));
	if (!waitUntil([&] { return player.mediaStatus() == QMediaPlayer::LoadedMedia || player.error() != QMediaPlayer::NoError; },
			loadTimeoutMilliseconds) || player.error() != QMediaPlayer::NoError) {
		print(QStringLiteral("FAIL load: %1").arg(player.errorString()));
		return 1;
	}
	player.play();
	waitUntil([] { return false; }, playSeconds * 1000);
	print(QStringLiteral("play duration=%1 ms position after %2 s=%3 ms")
		.arg(player.duration()).arg(playSeconds).arg(player.position()));
	return player.position() > 0 ? 0 : 1;
}

int ejectDisc(const QString &root)
{
	DiscDevice device(root);
	if (!device.isOpen() || !device.eject()) {
		print(QStringLiteral("FAIL eject: %1").arg(device.error()));
		return 1;
	}
	print(QStringLiteral("ejected %1").arg(root));
	return 0;
}

}

int main(int argc, char *argv[])
{
	QCoreApplication app(argc, argv);
	const QStringList arguments = app.arguments().mid(1);
	const QString command = arguments.value(0);
	if (command == QStringLiteral("list"))
		return listDiscs();
	if (command == QStringLiteral("read") && arguments.size() == 3)
		return readTrack(arguments[1].toInt(), arguments[2]);
	if (command == QStringLiteral("play") && arguments.size() == 2)
		return playFile(arguments[1]);
	if (command == QStringLiteral("eject") && arguments.size() == 2)
		return ejectDisc(arguments[1]);
	print(QStringLiteral("usage: disc_test list | read <track number> <output.wav> | play <file.wav> | eject <drive root>"));
	return 2;
}
