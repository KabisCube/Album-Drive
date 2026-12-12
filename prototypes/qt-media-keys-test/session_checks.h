#pragma once

#include <QStringList>

class Player;

// Finds the test's own media session through Windows' session manager (what the media overlay and the taskbar's
// media flyout use) and presses its buttons there, the same route media keys take. Other apps' sessions are never
// touched.
class SessionChecks {
public:
	SessionChecks(Player *player, const QString &appId);
	int run();
	QStringList lines() const;

private:
	void check(const QString &name, bool passed, const QString &detail = QString());

	Player *m_player;
	QString m_appId;
	QStringList m_lines;
	int m_failures = 0;
};
