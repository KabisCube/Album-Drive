#pragma once

#include <QAbstractNativeEventFilter>
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QWindow>

#include <windows.h>
#include <shobjidl.h>

// The previous, play/pause and next buttons under the taskbar thumbnail, ported from src/windows_taskbar.py
// (ITaskbarList3). Buttons are added once Windows sends TaskbarButtonCreated, and again whenever Explorer restarts.
class TaskbarButtons : public QObject, public QAbstractNativeEventFilter {
	Q_OBJECT
	Q_PROPERTY(bool added READ added NOTIFY changed)

public:
	explicit TaskbarButtons(QWindow *window, QObject *parent = nullptr);
	~TaskbarButtons() override;

	// Called by the player whenever playback or the track changes.
	Q_INVOKABLE void update(bool playing, bool previousEnabled, bool playEnabled, bool nextEnabled);

	bool added() const { return m_added; }
	int addCount() const { return m_addCount; }
	HRESULT lastResult() const { return m_lastResult; }
	QStringList shownNames() const { return m_shownNames; }
	QList<bool> shownEnabled() const { return m_shownEnabled; }
	UINT createdMessage() const { return m_createdMessage; }
	static UINT buttonId(int index);
	QString failure() const { return m_failure; }

	bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

signals:
	void previousClicked();
	void playClicked();
	void nextClicked();
	void changed();

private:
	void apply();

	QPointer<QWindow> m_window;
	ITaskbarList3 *m_taskbar = nullptr;
	bool m_comInitialized = false;
	UINT m_createdMessage = 0;
	QHash<QString, HICON> m_icons;
	bool m_added = false;
	int m_addCount = 0;
	HRESULT m_lastResult = E_PENDING;
	QString m_failure;
	// What the player wants shown, and what the taskbar shows now.
	QStringList m_wantedNames{QStringLiteral("previous"), QStringLiteral("play"), QStringLiteral("next")};
	QList<bool> m_wantedEnabled{false, false, false};
	QStringList m_shownNames;
	QList<bool> m_shownEnabled;
};
