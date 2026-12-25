// Checks ErrorLog (error_log.h) on its own: error_log_check <case> <folder>
//   messages   one message of each kind (a debug, which is left out, an info, a warning in a category, a critical,
//              and FFmpeg's estimate note), then exits normally
//   rotate     writes past the rotation size twice, so errors.log.1 and errors.log.2 are made
//   segfault, abort, exception, overflow   crashes: a null write, abort(), a throw nothing catches, endless recursion
// It prints the folder the log went to.
#include "settings/error_log.h"

#include <QCoreApplication>
#include <QLoggingCategory>

#include <cstdio>
#include <cstdlib>
#include <stdexcept>

namespace {
Q_LOGGING_CATEGORY(checkCategory, "album.check")
// Twice the 1 MiB rotation size and a little, in lines of this length.
constexpr int kRotateLineLength = 1000;
constexpr int kRotateLineCount = 2300;
// A frame big enough that the recursion overflows the stack soon.
constexpr int kOverflowFrameBytes = 4096;

int overflow(int depth)
{
	volatile char frame[kOverflowFrameBytes];
	frame[0] = char(depth);
	return overflow(depth + 1) + frame[0];
}
}

int main(int argc, char **argv)
{
	QCoreApplication app(argc, argv);
	QCoreApplication::setApplicationVersion(QStringLiteral("check"));
	if (argc < 3) {
		std::fprintf(stderr, "usage: error_log_check messages|rotate|segfault|abort|exception|overflow <folder>\n");
		return 2;
	}
	const QString kind = QString::fromLocal8Bit(argv[1]);
	const QString folder = ErrorLog::install(QString::fromLocal8Bit(argv[2]));
	std::printf("folder %s\n", qPrintable(folder));
	std::fflush(stdout);
	if (kind == QLatin1String("messages")) {
		qDebug("a debug line, left out");
		qInfo("an info line");
		qCWarning(checkCategory, "a warning in a category");
		qCritical("a critical line");
		qWarning("\"FFmpeg log: Estimating duration from bitrate, this may be inaccurate\n\"");
	} else if (kind == QLatin1String("rotate")) {
		const QByteArray line(kRotateLineLength, 'x');
		for (int index = 0; index < kRotateLineCount; ++index)
			qWarning("%d %s", index, line.constData());
	} else if (kind == QLatin1String("segfault")) {
		volatile int *nowhere = nullptr;
		*nowhere = 1;
	} else if (kind == QLatin1String("abort")) {
		std::abort();
	} else if (kind == QLatin1String("exception")) {
		throw std::runtime_error("a check exception");
	} else if (kind == QLatin1String("overflow")) {
		return overflow(0);
	}
	return 0;
}
