// Prints each key's scratches (case_finish.h) as one JSON line, for tools/check_case_finish.py to compare with
// the Python app's case_finish.finish_for_album. Keys are read one per line from standard input.
#include "case/case_finish.h"

#include <QJsonDocument>
#include <QTextStream>

int main()
{
	QTextStream input(stdin);
	QTextStream output(stdout);
	QString key;
	while (input.readLineInto(&key))
		output << QJsonDocument(albumScratches(key)).toJson(QJsonDocument::Compact) << '\n';
	return 0;
}
