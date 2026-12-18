// For each image path on standard input, prints the five cover theme colours (background, text, highlight, accent,
// background accent) or "none", for tools/check_theme_colors.py to compare with the Python app's
// app_theme.artwork_theme_colors. An argument "--mode light" or "--mode dark" picks the theme brightness ("any" by
// default).
#include "theme/artwork_theme.h"

#include <QFile>
#include <QGuiApplication>
#include <QTextStream>

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);  // image plugins (JPEG) need the application object
	const QStringList arguments = app.arguments();
	const qsizetype modeAt = arguments.indexOf(QStringLiteral("--mode"));
	const ArtworkThemeMode mode = artworkThemeMode(modeAt >= 0 && modeAt + 1 < arguments.size()
		? arguments.at(modeAt + 1) : QStringLiteral("any"));
	QTextStream input(stdin);
	QTextStream output(stdout);
	QString path;
	while (input.readLineInto(&path)) {
		QFile file(path);
		if (!file.open(QIODevice::ReadOnly)) {
			output << "unreadable\n";
			continue;
		}
		const std::optional<ThemeColors> colors = artworkThemeColors(file.readAll(), mode);
		if (colors)
			output << colors->background.name() << ' ' << colors->text.name() << ' ' << colors->highlight.name() << ' '
				   << colors->accent.name() << ' ' << colors->backgroundAccent.name() << '\n';
		else
			output << "none\n";
		output.flush();
	}
	return 0;
}
