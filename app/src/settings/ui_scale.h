// ui_scale: the interface scale chosen in the settings, applied through Qt's own scale factor (QT_SCALE_FACTOR).
// Qt reads it once, while the application starts, so the saved choice is read before the app exists and a new choice
// applies when Album Drive restarts. It multiplies the system's display scale. Also restart_app: the settings' Restart
// now buttons start a new Album Drive once this one has closed and saved everything.
#pragma once

#include <QObject>

class UiScale : public QObject
{
	Q_OBJECT
	// The scale this run started with, to tell whether a new choice still needs a restart.
	Q_PROPERTY(double active READ active CONSTANT)
	Q_PROPERTY(bool restartRequested READ restartRequested NOTIFY restartRequestedChanged)

public:
	// apply_ui_scale: sets Qt's scale factor from the saved setting. Call before the application is made.
	static void applyBeforeApp();
	// The nearest of the slider's stops (nearest_ui_scale); anything unreadable is the normal size.
	static double nearestStop(const QVariant &value);

	explicit UiScale(QObject *parent = nullptr);
	double active() const;
	bool restartRequested() const { return m_restartRequested; }
	// request_restart's flag: the app starts again once this run has ended.
	Q_INVOKABLE void requestRestart();
	// restart_app, after the event loop has ended (so the closing window has saved and synced every setting).
	void restartIfRequested() const;

signals:
	void restartRequestedChanged();

private:
	bool m_restartRequested = false;
};
