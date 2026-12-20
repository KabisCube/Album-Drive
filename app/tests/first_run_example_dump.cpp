// The first time setup's example pictures (firstRunExample), for comparing with the Python app's
// first_run.example_image: first_run_example_dump <Album Round font file> <output folder> <theme background>
// writes <output>/example-<mode>.png at 512 px for every colour choice, in the app's interface font as the app sets
// it (InterfaceFont: Album Round, no hinting).
#include "settings/first_run_examples.h"

#include <QDir>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>

#include <cstdio>

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);
	const QStringList arguments = app.arguments();
	constexpr int kArguments = 4;
	if (arguments.size() != kArguments) {
		std::fprintf(stderr, "usage: first_run_example_dump <font file> <output folder> <theme background>\n");
		return 1;
	}
	QFontDatabase::addApplicationFont(arguments.at(1));
	constexpr int kInterfacePointSize = 10;
	QFont font(QStringLiteral("Album Round"), kInterfacePointSize);
	font.setHintingPreference(QFont::PreferNoHinting);
	QGuiApplication::setFont(font);
	const QDir output(arguments.at(2));
	for (const char *mode : {"any", "dark", "light", "fixed_dark", "fixed_light"})
		firstRunExample(QString::fromLatin1(mode), QColor(arguments.at(3)))
			.save(output.filePath(QStringLiteral("example-%1.png").arg(QString::fromLatin1(mode))));
	return 0;
}
