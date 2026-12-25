#include "ui_scale.h"

#include <QCoreApplication>
#include <QProcess>
#include <QSettings>
#include <QStringList>

#include <array>
#include <cmath>

#ifdef Q_OS_ANDROID
#include <QJniObject>
#include <QtCore/qcoreapplication_platform.h>
#endif

namespace {
const QString kUiScaleKey = QStringLiteral("ui_scale");
constexpr double kUiScaleDefault = 1.0;
// UI_SCALE_STOPS: the usual monitor scales, one per slider step (SettingsCatalog.js's uiScaleStops).
constexpr std::array kUiScaleStops{0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0};
const char *const kScaleVariable = "QT_SCALE_FACTOR";
// AppSettings' store: made here before the application exists, so it is named in full.
const QString kSettingsName = QStringLiteral("Album Drive");

double activeScale = kUiScaleDefault;
// Whether QT_SCALE_FACTOR is this app's doing, so a restart drops it and the new run reads the new choice.
bool setByAlbumDrive = false;

// ui_scale_supported: Python leaves it out on Android (phones have their own scaling); the rewrite offers it there
// too (the user's request).
constexpr bool kScaleSupported = true;
}  // namespace

double UiScale::nearestStop(const QVariant &value)
{
	bool readable = false;
	const double wanted = value.toDouble(&readable);
	if (!readable || !std::isfinite(wanted))
		return kUiScaleDefault;
	double nearest = kUiScaleStops.front();
	for (const double stop : kUiScaleStops) {
		if (std::abs(stop - wanted) < std::abs(nearest - wanted))
			nearest = stop;
	}
	return nearest;
}

void UiScale::applyBeforeApp()
{
	if (!kScaleSupported)
		return;
	const QSettings store(kSettingsName, kSettingsName);
	const double scale = nearestStop(store.value(kUiScaleKey, kUiScaleDefault));
	activeScale = scale;
	// Someone set Qt's scale themselves when starting the app: theirs wins.
	if (qEnvironmentVariableIsSet(kScaleVariable))
		return;
	if (scale != kUiScaleDefault) {
		qputenv(kScaleVariable, QByteArray::number(scale));
		setByAlbumDrive = true;
	}
}

UiScale::UiScale(QObject *parent)
	: QObject(parent)
{
}

double UiScale::active() const
{
	return activeScale;
}

void UiScale::requestRestart()
{
	if (m_restartRequested)
		return;
	m_restartRequested = true;
	emit restartRequestedChanged();
}

void UiScale::restartIfRequested() const
{
	if (!m_restartRequested)
		return;
	// The new process inherits this environment, and must read the newly chosen scale instead.
	if (setByAlbumDrive)
		qunsetenv(kScaleVariable);
#ifdef Q_OS_ANDROID
	// No process of its own can be started on Android: the activity starts the app's launch activity in a new task
	// and ends this process, so Android starts a new one for it (AlbumDriveActivity.restartApp).
	const QJniObject context = QNativeInterface::QAndroidApplication::context();
	QJniObject::callStaticMethod<void>("org/albumdrive/AlbumDriveActivity", "restartApp", "(Landroid/content/Context;)V",
		context.object());
	return;
#endif
	const QStringList arguments = QCoreApplication::arguments().mid(1);
	if (!QProcess::startDetached(QCoreApplication::applicationFilePath(), arguments))
		qWarning("Could not start Album Drive again");
}
