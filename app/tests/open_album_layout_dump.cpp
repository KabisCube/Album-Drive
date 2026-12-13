// Reads JSON lines {"x", "width", "height", "sideRoom", "windowWidth", "title", "numbers", "portrait"} from stdin (a presentation
// rect in the window, the album's title and track numbers) and prints, per line, OpenAlbumLayout's layouts and the
// booklet's insides at the chosen orientation's rest, as JSON, for app/tools/check_open_album_layout.py.
// Usage: open_album_layout_dump <font file>
#include "case/open_album_layout.h"

#include <QFontDatabase>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRectF>

#include <iostream>
#include <string>

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);
	if (argc < 2) {
		std::cerr << "usage: open_album_layout_dump <font file>\n";
		return 2;
	}
	const int fontId = QFontDatabase::addApplicationFont(QString::fromLocal8Bit(argv[1]));
	if (fontId < 0) {
		std::cerr << "could not load the font\n";
		return 1;
	}
	const QString family = QFontDatabase::applicationFontFamilies(fontId).value(0);
	const OpenAlbumLayout layout;
	std::string line;
	while (std::getline(std::cin, line)) {
		const QJsonObject input = QJsonDocument::fromJson(QByteArray::fromStdString(line)).object();
		QStringList numbers;
		for (const QJsonValue &number : input.value(QStringLiteral("numbers")).toArray())
			numbers.append(number.toString());
		const QString title = input.value(QStringLiteral("title")).toString();
		const double x = input.value(QStringLiteral("x")).toDouble();
		const double windowWidth = input.value(QStringLiteral("windowWidth")).toDouble();
		const QVariantMap layouts = layout.layouts(x, input.value(QStringLiteral("width")).toDouble(),
			input.value(QStringLiteral("height")).toDouble(),
			input.value(QStringLiteral("sideRoom")).toDouble(), windowWidth, title, numbers, family);
		const QString orientation = input.value(QStringLiteral("portrait")).toBool() ? QStringLiteral("portrait")
																					  : QStringLiteral("landscape");
		const QVariantMap rest = layouts.value(orientation).toMap();
		const QVariantMap bookletRect = rest.value(QStringLiteral("booklet")).toMap();
		const QRectF booklet(bookletRect.value(QStringLiteral("x")).toDouble(), bookletRect.value(QStringLiteral("y")).toDouble(),
			bookletRect.value(QStringLiteral("width")).toDouble(), bookletRect.value(QStringLiteral("height")).toDouble());
		QVariantMap output = layouts;
		output.insert(QStringLiteral("inside"), layout.booklet(booklet, x, windowWidth, title, numbers, family));
		std::cout << QJsonDocument(QJsonObject::fromVariantMap(output)).toJson(QJsonDocument::Compact).toStdString() << '\n';
	}
	return 0;
}
