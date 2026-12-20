// Runs AppUpdates::installArchive on its own, as an update unpacks over the app's folder:
// app_update_install <zip> <folder> <program name>   unpack over folder, as if program name were the running app
// app_update_install --cleanup <folder>               remove_replaced_files, as the next start does
// Prints "installed" or the problem.
#include "app_updates.h"

#include <QCoreApplication>
#include <QFileInfo>

#include <cstdio>

int main(int argc, char *argv[])
{
	QCoreApplication app(argc, argv);
	const QStringList arguments = app.arguments().mid(1);
	if (arguments.size() == 2 && arguments[0] == QLatin1String("--cleanup")) {
		AppUpdates::removeReplacedFiles(arguments[1]);
		std::printf("cleaned\n");
		return 0;
	}
	if (arguments.size() != 3) {
		std::printf("usage: app_update_install <zip> <folder> <program name> | --cleanup <folder>\n");
		return 2;
	}
	AppUpdates::setProgramName(arguments[2]);
	const QString problem = AppUpdates::installArchive(QFileInfo(arguments[0]).absoluteFilePath(), arguments[1]);
	std::printf("%s\n", problem.isEmpty() ? "installed" : qPrintable(problem));
	return problem.isEmpty() ? 0 : 1;
}
