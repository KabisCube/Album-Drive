#include "session_checks.h"

#include "player.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QImage>
#include <QThread>

#include <winrt/base.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Media.Control.h>
#include <winrt/Windows.Storage.Streams.h>

#include <chrono>
#include <functional>

using winrt::Windows::Foundation::AsyncStatus;
using winrt::Windows::Media::Control::GlobalSystemMediaTransportControlsSession;
using winrt::Windows::Media::Control::GlobalSystemMediaTransportControlsSessionManager;
using winrt::Windows::Media::Control::GlobalSystemMediaTransportControlsSessionPlaybackStatus;

namespace {
constexpr int kPollMs = 10;
constexpr int kStepTimeoutMs = 5000;
constexpr qint64 kSeekTargetMs = 30000;
constexpr qint64 kSeekToleranceMs = 1500;

// Waits for a WinRT operation without blocking the GUI thread, which C++/WinRT does not allow on this thread.
template <typename Operation>
auto finish(const Operation &operation)
{
	while (operation.Status() == AsyncStatus::Started) {
		QCoreApplication::processEvents();
		QThread::msleep(kPollMs);
	}
	return operation.GetResults();
}

bool waitUntil(const std::function<bool()> &condition)
{
	QElapsedTimer timer;
	timer.start();
	while (!condition()) {
		if (timer.elapsed() > kStepTimeoutMs)
			return false;
		QCoreApplication::processEvents();
		QThread::msleep(kPollMs);
	}
	return true;
}

QString fromHString(const winrt::hstring &text)
{
	return QString::fromWCharArray(text.c_str(), int(text.size()));
}
}

SessionChecks::SessionChecks(Player *player, const QString &appId)
	: m_player(player)
	, m_appId(appId)
{
}

QStringList SessionChecks::lines() const
{
	return m_lines;
}

void SessionChecks::check(const QString &name, bool passed, const QString &detail)
{
	if (!passed)
		++m_failures;
	m_lines.append(QStringLiteral("%1 %2%3").arg(passed ? QStringLiteral("PASS") : QStringLiteral("FAIL"), name,
		detail.isEmpty() ? QString() : QStringLiteral(": ") + detail));
}

int SessionChecks::run()
{
	try {
		m_player->play();
		waitUntil([&]() { return m_player->isPlaying(); });
		const auto manager = finish(GlobalSystemMediaTransportControlsSessionManager::RequestAsync());
		GlobalSystemMediaTransportControlsSession session{nullptr};
		QStringList otherSessions;
		waitUntil([&]() {
			for (const auto &candidate : manager.GetSessions()) {
				const QString id = fromHString(candidate.SourceAppUserModelId());
				if (id == m_appId)
					session = candidate;
				else if (!otherSessions.contains(id))
					otherSessions.append(id);
			}
			return bool(session);
		});
		check(QStringLiteral("Windows lists the test's media session"), bool(session),
			QStringLiteral("other sessions: %1").arg(otherSessions.isEmpty() ? QStringLiteral("none") : otherSessions.join(QStringLiteral(", "))));
		if (!session)
			return m_failures;

		auto sessionTitle = [&]() { return fromHString(finish(session.TryGetMediaPropertiesAsync()).Title()); };
		const auto properties = finish(session.TryGetMediaPropertiesAsync());
		check(QStringLiteral("the overlay shows the title, artist and album"),
			fromHString(properties.Title()) == m_player->title() && fromHString(properties.Artist()) == m_player->artist()
				&& fromHString(properties.AlbumTitle()) == m_player->album(),
			QStringLiteral("'%1' by '%2' on '%3'").arg(fromHString(properties.Title()), fromHString(properties.Artist()),
				fromHString(properties.AlbumTitle())));
		check(QStringLiteral("the overlay has a cover"), waitUntil([&]() {
			return bool(finish(session.TryGetMediaPropertiesAsync()).Thumbnail());
		}));
		QImage cover;
		QString coverDetail = QStringLiteral("no cover");
		if (const auto thumbnail = finish(session.TryGetMediaPropertiesAsync()).Thumbnail()) {
			const auto stream = finish(thumbnail.OpenReadAsync());
			const auto size = uint32_t(stream.Size());
			winrt::Windows::Storage::Streams::DataReader reader(stream);
			finish(reader.LoadAsync(size));
			QByteArray bytes(int(size), Qt::Uninitialized);
			reader.ReadBytes(winrt::array_view<uint8_t>(reinterpret_cast<uint8_t *>(bytes.data()), reinterpret_cast<uint8_t *>(bytes.data()) + size));
			cover.loadFromData(bytes);
			coverDetail = QStringLiteral("%1 bytes, type '%2', %3x%4").arg(size).arg(fromHString(stream.ContentType()))
				.arg(cover.width()).arg(cover.height());
		}
		check(QStringLiteral("the cover reads back as a picture"), !cover.isNull(), coverDetail);
		auto sessionPlaying = [&]() {
			return session.GetPlaybackInfo().PlaybackStatus() == GlobalSystemMediaTransportControlsSessionPlaybackStatus::Playing;
		};
		check(QStringLiteral("the overlay shows it playing"), waitUntil(sessionPlaying));

		finish(session.TryTogglePlayPauseAsync());
		check(QStringLiteral("play/pause key pauses"), waitUntil([&]() { return !m_player->isPlaying() && !sessionPlaying(); }));
		finish(session.TryTogglePlayPauseAsync());
		check(QStringLiteral("play/pause key resumes"), waitUntil([&]() { return m_player->isPlaying() && sessionPlaying(); }));

		const QString firstTitle = m_player->title();
		finish(session.TrySkipNextAsync());
		const bool wentNext = waitUntil([&]() {
			return m_player->trackIndex() == 1 && sessionTitle() == m_player->title() && m_player->title() != firstTitle;
		});
		check(QStringLiteral("next key goes to the next track, and the overlay follows"), wentNext,
			QStringLiteral("now '%1'").arg(m_player->title()));
		finish(session.TrySkipPreviousAsync());
		const bool wentBack = waitUntil([&]() { return m_player->trackIndex() == 0 && sessionTitle() == firstTitle; });
		check(QStringLiteral("previous key goes back, and the overlay follows"), wentBack,
			QStringLiteral("now '%1'").arg(m_player->title()));

		const auto target = std::chrono::duration_cast<winrt::Windows::Foundation::TimeSpan>(std::chrono::milliseconds(kSeekTargetMs));
		finish(session.TryChangePlaybackPositionAsync(target.count()));
		const bool sought = waitUntil([&]() { return std::abs(m_player->position() - kSeekTargetMs) < kSeekToleranceMs; });
		check(QStringLiteral("seeking from the overlay moves the player"), sought,
			QStringLiteral("position %1 ms").arg(m_player->position()));
		const auto timeline = session.GetTimelineProperties();
		const qint64 end = std::chrono::duration_cast<std::chrono::milliseconds>(timeline.EndTime()).count();
		check(QStringLiteral("the overlay knows the track length"), end > kSeekTargetMs, QStringLiteral("%1 ms").arg(end));
	} catch (const winrt::hresult_error &error) {
		check(QStringLiteral("session manager calls"), false, QString::fromWCharArray(error.message().c_str()));
	}
	return m_failures;
}
