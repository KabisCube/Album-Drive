#include "once_per_frame.h"

OncePerFrame::OncePerFrame(QQuickItem *parent)
	: QQuickItem(parent)
{
}

void OncePerFrame::setInputs(const QVariantList &inputs)
{
	if (inputs == m_inputs)
		return;
	m_inputs = inputs;
	emit inputsChanged();
	if (m_complete)
		polish();
}

void OncePerFrame::componentComplete()
{
	QQuickItem::componentComplete();
	m_complete = true;
	emit update();
}

void OncePerFrame::updatePolish()
{
	emit update();
}
