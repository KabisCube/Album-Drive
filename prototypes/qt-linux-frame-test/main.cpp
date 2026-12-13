// The Linux half of Album Drive's window frame (src/window_frame.py) in Qt Quick, to try by hand on X11 and Wayland:
// a frameless window whose title bar moves it with startSystemMove(), eight resize grips that call
// startSystemResize(), double-click to maximize, and minimize/maximize/close buttons.
// It also checks the app's Linux identity and media keys:
//   - the desktop file name "album-drive" and the window icon (does the taskbar show the icon on Wayland without an
//     installed .desktop file?), and
//   - an MPRIS player on the session bus, with Qt's own media key events logged too, to see whether one press of a
//     media key arrives once (MPRIS or a key event) or twice, with the window in front and in the background.
// Usage: linux_frame_test [move=press|move=drag]
//   move=press (default) starts the move on the press, as the app does; move=drag waits for a drag (a DragHandler).
// Every event is printed with the time since start, and shown in the window.

#include "media_player_bus.h"

#include <QElapsedTimer>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QTextStream>

class TestLog : public QObject
{
	Q_OBJECT

public:
	explicit TestLog(QObject *parent = nullptr) : QObject(parent) { m_clock.start(); }

	Q_INVOKABLE void line(const QString &text)
	{
		constexpr double kMillisecondsPerSecond = 1000.0;
		const QString stamped = QStringLiteral("[%1 s] %2").arg(m_clock.elapsed() / kMillisecondsPerSecond, 0, 'f', 2).arg(text);
		QTextStream(stdout) << stamped << Qt::endl;
		emit added(stamped);
	}

signals:
	void added(const QString &line);

private:
	QElapsedTimer m_clock;
};

int main(int argc, char *argv[])
{
	QGuiApplication app(argc, argv);
	// As app_identity.configure_app: the Wayland app id, which the desktop matches to album-drive.desktop.
	app.setDesktopFileName(QStringLiteral("album-drive"));
	app.setApplicationDisplayName(QStringLiteral("Album Drive frame test"));
	app.setWindowIcon(QIcon(QStringLiteral(":/icons/album-drive.png")));

	const QString moveMode = app.arguments().contains(QStringLiteral("move=drag")) ? QStringLiteral("drag") : QStringLiteral("press");
	TestLog log;
	MediaPlayerBus mediaBus;
	QObject::connect(&mediaBus, &MediaPlayerBus::commandReceived, &log, [&log](const QString &command) {
		log.line(QStringLiteral("MPRIS %1").arg(command));
	});
	// Reported as playing from the start, like a player in use (Play, Pause and PlayPause then change it, in
	// media_player_bus.cpp), so the desktop treats it as the player the media keys belong to.
	mediaBus.setPlaying(true);
	log.line(QStringLiteral("Platform: %1, Qt %2, move=%3").arg(QGuiApplication::platformName(), QString::fromLatin1(qVersion()), moveMode));
	log.line(QStringLiteral("MPRIS player registered: %1").arg(mediaBus.registered() ? QStringLiteral("yes") : QStringLiteral("no")));

	QQmlApplicationEngine engine;
	engine.rootContext()->setContextProperty(QStringLiteral("testLog"), &log);
	engine.rootContext()->setContextProperty(QStringLiteral("mediaBus"), &mediaBus);
	engine.rootContext()->setContextProperty(QStringLiteral("moveMode"), moveMode);
	QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, []() { QCoreApplication::exit(1); },
		Qt::QueuedConnection);
	engine.loadFromModule("LinuxFrameTest", "Main");
	return app.exec();
}

#include "main.moc"
