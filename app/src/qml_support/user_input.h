// PlayerWindow.eventFilter's cancel_browsing_restore: tells when the user presses a mouse button, turns the wheel,
// touches the screen or presses a key anywhere in the app, so restoring the last run's place stops at once and never
// moves anything the user has started on.
#pragma once

#include <QObject>

class UserInput : public QObject
{
	Q_OBJECT

public:
	// Watches the whole application's events.
	explicit UserInput(QObject *parent = nullptr);

signals:
	void happened();

protected:
	bool eventFilter(QObject *watched, QEvent *event) override;
};
