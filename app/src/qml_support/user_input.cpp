#include "user_input.h"

#include <QCoreApplication>
#include <QEvent>

UserInput::UserInput(QObject *parent)
	: QObject(parent)
{
	QCoreApplication::instance()->installEventFilter(this);
}

bool UserInput::eventFilter(QObject *watched, QEvent *event)
{
	switch (event->type()) {
	case QEvent::MouseButtonPress:
	case QEvent::Wheel:
	case QEvent::KeyPress:
	case QEvent::TouchBegin:
		emit happened();
		break;
	default:
		break;
	}
	return QObject::eventFilter(watched, event);
}
