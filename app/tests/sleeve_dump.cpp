// The handwritten sleeves of albums without art (SleeveStore, paintSleeve), for comparing with the Python app's
// cd_case_image: sleeve_dump <fonts folder> <output folder> <ink> <maximum size> <title> <album folder> ...
// Each album's artist font is chosen as the app chooses it (saved in the settings, so run with a fresh
// XDG_CONFIG_HOME); it writes <output>/sleeve-<n>.png and prints {"title", "folder", "family"} per album.
#include "case/sleeve_store.h"

#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>

#include <cstdio>

namespace {
constexpr int kFixedArguments = 5;
}

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);
	const QStringList arguments = app.arguments();
	if (arguments.size() < kFixedArguments || (arguments.size() - kFixedArguments) % 2 != 0) {
		std::fprintf(stderr, "usage: sleeve_dump <fonts folder> <output folder> <ink> <maximum size> (<title> <album folder>)...\n");
		return 1;
	}
	const QDir handwriting(arguments.at(1) + QStringLiteral("/handwriting"));
	QList<HandwritingFont> fonts;
	for (const QString &name : handwriting.entryList({QStringLiteral("*.ttf"), QStringLiteral("*.otf")}, QDir::Files, QDir::Name)) {
		const int loaded = QFontDatabase::addApplicationFont(handwriting.filePath(name));
		for (const QString &family : QFontDatabase::applicationFontFamilies(loaded)) {
			const QStringList styles = QFontDatabase::styles(family);
			fonts.append({name, family, styles.isEmpty() ? QString() : styles.first()});
		}
	}
	SleeveStore store(fonts);
	store.setInk(arguments.at(3));
	store.setMaximumSize(arguments.at(4).toInt());
	for (int index = kFixedArguments; index + 1 < arguments.size(); index += 2) {
		const QString title = arguments.at(index);
		const QString folder = arguments.at(index + 1);
		store.remember(folder, title, folder);
		const Sleeve sleeve = store.sleeve(folder);
		const int number = (index - kFixedArguments) / 2;
		paintSleeve(sleeve).save(arguments.at(2) + QStringLiteral("/sleeve-%1.png").arg(number));
		std::printf("%s\n", QJsonDocument(QJsonObject{{QStringLiteral("title"), title}, {QStringLiteral("folder"), folder},
			{QStringLiteral("family"), sleeve.family}}).toJson(QJsonDocument::Compact).constData());
	}
	return 0;
}
