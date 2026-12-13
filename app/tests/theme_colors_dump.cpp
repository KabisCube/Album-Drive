// For each image path on standard input, prints the five cover theme colours (background, text, highlight, accent,
// background accent) or "none", for tools/check_theme_colors.py to compare with the Python app's
// app_theme.artwork_theme_colors.
#include "theme/artwork_theme.h"

#include <QFile>
#include <QGuiApplication>
#include <QTextStream>

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);  // image plugins (JPEG) need the application object
	QTextStream input(stdin);
	QTextStream output(stdout);
	QString path;
	while (input.readLineInto(&path)) {
		QFile file(path);
		if (!file.open(QIODevice::ReadOnly)) {
			output << "unreadable\n";
			continue;
		}
		const std::optional<ThemeColors> colors = artworkThemeColors(file.readAll());
		if (colors)
			output << colors->background.name() << ' ' << colors->text.name() << ' ' << colors->highlight.name() << ' '
				   << colors->accent.name() << ' ' << colors->backgroundAccent.name() << '\n';
		else
			output << "none\n";
		output.flush();
	}
	return 0;
}
