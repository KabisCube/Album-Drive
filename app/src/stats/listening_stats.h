// listening_stats: counts what is listened to, for the settings' Stats tab and the yearly recap.
// A song counts as played once it has been heard for kPlayedSeconds, or half of it when it is shorter. Heard time only
// grows while the position moves about as fast as the clock, so seeking does not count. Plays are kept in their own
// SQLite file in the app's data folder (ListeningLog), which updates and cache clearing leave alone.
#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QString>
#include <QVariant>

class AppSettings;
class Playback;

class ListeningStats : public QObject
{
	Q_OBJECT
	// Grows whenever the saved plays change (a play recorded, the stats cleared), so what shows them reads again.
	Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)

public:
	// tracking: false makes it count nothing (the development checks, which play with no one listening).
	ListeningStats(Playback *playback, AppSettings *settings, bool tracking, QObject *parent = nullptr);
	~ListeningStats() override;

	int revision() const { return m_revision; }
	// ListeningLog.years: every year with plays, newest first.
	Q_INVOKABLE QVariantList years();
	Q_INVOKABLE bool hasPlays(int year);
	// ListeningLog.summary for a year, or all time for an undefined/null year: {year, plays, seconds,
	// differentSongs, songs, albums, genres}, each list [{name, detail, count, folder, path}] at most limit long.
	// Nothing saved yet: plays 0.
	Q_INVOKABLE QVariantMap summary(const QVariant &year, int limit = kTopCount);
	// ListeningLog.clear: every saved play removed.
	Q_INVOKABLE void clear();
	// pending_recap: last year's summary while tracking is on, that year has plays and its recap has not been shown
	// (recap_shown_year below it); otherwise null.
	Q_INVOKABLE QVariant pendingRecap();

	static constexpr int kTopCount = 5;

signals:
	void revisionChanged();

private:
	// PlayTracker.start / finish / position_changed.
	void start();
	void finish();
	void positionMoved();
	qint64 neededMs() const;
	void record();
	void saveHeardTime();
	bool trackingEnabled() const;
	// The database, opened (and made) on first use; false when it cannot be.
	bool open(bool create);
	QVariantList top(const QVariant &year, const QString &name, const QString &detail, int limit);
	void changed();

	Playback *m_playback;
	AppSettings *m_settings;
	bool m_tracking;
	QString m_connection;
	int m_revision = 0;
	// The track being heard (its map and its album's), empty when none.
	QVariantMap m_track;
	QVariantMap m_album;
	// The saved play's row (0: heard but not saved, as with tracking off; -1: not counted yet).
	qint64 m_play = -1;
	qint64 m_heardMs = 0;
	qint64 m_savedMs = 0;
	qint64 m_lastPosition = -1;
	QElapsedTimer m_clock;
};
