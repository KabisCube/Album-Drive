// For each image path on standard input, prints "<tray colour or none> <md5 of the 48 x 48 RGBA sample>", for
// tools/check_tray_colors.py to compare with the Python app's case_shell.artwork_tray_color and Pillow.
#include "case/artwork_image.h"
#include "case/tray_color.h"

#include <QCryptographicHash>
#include <QFile>
#include <QGuiApplication>
#include <QTextStream>
#include <algorithm>

namespace {
constexpr int kSampleSide = 48;  // case_shell.artwork_tray_color's sample
}

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);  // image plugins (JPEG) need the application object
	QTextStream input(stdin);
	QTextStream output(stdout);
	QString path;
	while (input.readLineInto(&path)) {
		QFile file(path);
		if (!file.open(QIODevice::ReadOnly)) {
			output << "unreadable -\n";
			continue;
		}
		const QByteArray bytes = file.readAll();
		const QColor tray = artworkTrayColor(bytes);
		QImage decoded = decodeArtwork(bytes).convertToFormat(QImage::Format_RGBA8888);
		const int side = std::min(decoded.width(), decoded.height());
		const QImage sample = pillowResizeRgba(decoded.copy((decoded.width() - side) / 2, (decoded.height() - side) / 2, side, side),
			kSampleSide, kSampleSide);
		QCryptographicHash hash(QCryptographicHash::Md5);
		for (int row = 0; row < sample.height(); ++row)
			hash.addData(QByteArrayView(reinterpret_cast<const char *>(sample.constScanLine(row)), sample.width() * 4));
		output << (tray.isValid() ? tray.name() : QStringLiteral("none")) << ' ' << hash.result().toHex() << '\n';
		output.flush();
	}
	return 0;
}
