// Answers color_rules questions read from standard input, one per line, for tools/check_color_rules.py:
//   readable <background> <preferred>              -> readablePaperText
//   text <minimum> <background,...> <colour,...>   -> artworkTextColor (an empty palette is written "-")
//   contrast <first> <second>                      -> colorContrast, as Python's repr of the float
#include "theme/color_rules.h"

#include <QCoreApplication>
#include <QTextStream>

namespace {
QList<QColor> colorList(const QString &text)
{
	QList<QColor> colors;
	if (text == QStringLiteral("-"))
		return colors;
	for (const QString &name : text.split(QLatin1Char(',')))
		colors.append(QColor(name));
	return colors;
}
}  // namespace

int main(int argc, char **argv)
{
	QCoreApplication app(argc, argv);
	QTextStream input(stdin);
	QTextStream output(stdout);
	QString line;
	while (input.readLineInto(&line)) {
		const QStringList parts = line.split(QLatin1Char(' '));
		if (parts.at(0) == QStringLiteral("readable"))
			output << readablePaperText(QColor(parts.at(1)), QColor(parts.at(2))).name() << '\n';
		else if (parts.at(0) == QStringLiteral("text"))
			output << artworkTextColor(colorList(parts.at(2)), colorList(parts.at(3)), parts.at(1).toDouble()).name() << '\n';
		else
			output << QString::number(colorContrast(QColor(parts.at(1)), QColor(parts.at(2))), 'r', 17) << '\n';
	}
	return 0;
}
