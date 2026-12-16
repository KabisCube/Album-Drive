// Recomputes something at most once a frame, just before the frame is drawn: QML sets `inputs` from everything the
// result depends on, and handles `update` by computing it. A binding computes again for every input that changes, so
// a window resize that moves, resizes and re-leans a raised shape one value at a time built it several times over;
// this builds it once, in Qt Quick's polish step (the same frame, never a frame late). The first update comes at
// once, when the item is complete, so the result exists before anything is drawn. Unchanged inputs do nothing.
#pragma once

#include <QQuickItem>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

class OncePerFrame : public QQuickItem
{
	Q_OBJECT
	QML_ELEMENT
	Q_PROPERTY(QVariantList inputs READ inputs WRITE setInputs NOTIFY inputsChanged)

public:
	explicit OncePerFrame(QQuickItem *parent = nullptr);

	QVariantList inputs() const { return m_inputs; }
	void setInputs(const QVariantList &inputs);

signals:
	void inputsChanged();
	void update();

protected:
	void componentComplete() override;
	void updatePolish() override;

private:
	QVariantList m_inputs;
	bool m_complete = false;
};
