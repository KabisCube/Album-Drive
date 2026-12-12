// Prints every key of a settings.ini as C++ QSettings reads it: key, value type, value.
// compare.py prints the same through PySide6, the way the current app reads it.
// Usage: settings_dump <settings.ini>   (only reads the file)

#include <QCoreApplication>
#include <QSettings>
#include <QStringList>

#include <cstdio>

int main(int argc, char *argv[])
{
	QCoreApplication app(argc, argv);
	if (app.arguments().size() != 2) {
		std::printf("usage: settings_dump <settings.ini>\n");
		return 2;
	}
	const QSettings settings(app.arguments().at(1), QSettings::IniFormat);
	QStringList keys = settings.allKeys();
	keys.sort();
	for (const QString &key : keys) {
		const QVariant value = settings.value(key);
		const QString text = value.typeId() == QMetaType::QByteArray ? QString::fromLatin1(value.toByteArray().toHex())
			: value.typeId() == QMetaType::QStringList ? value.toStringList().join(QStringLiteral("|")) : value.toString();
		std::printf("%s\t%s\t%s\n", key.toUtf8().constData(), value.typeName(), text.toUtf8().constData());
	}
	return 0;
}
