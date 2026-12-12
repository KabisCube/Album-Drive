#include "media_controls.h"

#include <QBuffer>
#include <QMetaObject>
#include <QWindow>

#include <windows.h>
#include <SystemMediaTransportControlsInterop.h>

#include <winrt/base.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

#include <chrono>

using winrt::Windows::Foundation::TimeSpan;
using winrt::Windows::Media::MediaPlaybackStatus;
using winrt::Windows::Media::MediaPlaybackType;
using winrt::Windows::Media::PlaybackPositionChangeRequestedEventArgs;
using winrt::Windows::Media::SystemMediaTransportControls;
using winrt::Windows::Media::SystemMediaTransportControlsButton;
using winrt::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs;
using winrt::Windows::Media::SystemMediaTransportControlsTimelineProperties;
using winrt::Windows::Storage::Streams::DataWriter;
using winrt::Windows::Storage::Streams::InMemoryRandomAccessStream;
using winrt::Windows::Storage::Streams::RandomAccessStreamReference;

namespace {
constexpr int kCoverSize = 300;
constexpr double kNormalRate = 1.0;  // what Windows' media overlay shows at most; full-size covers are hundreds of KB

winrt::hstring toHString(const QString &text)
{
	return winrt::hstring(reinterpret_cast<const wchar_t *>(text.utf16()), winrt::hstring::size_type(text.size()));
}

TimeSpan toTimeSpan(qint64 milliseconds)
{
	return std::chrono::duration_cast<TimeSpan>(std::chrono::milliseconds(milliseconds));
}
}

struct MediaControls::State {
	SystemMediaTransportControls controls{nullptr};
	winrt::event_token buttonToken;
	winrt::event_token seekToken;
};

MediaControls::MediaControls(QWindow *window, QObject *parent)
	: QObject(parent)
	, m_state(std::make_unique<State>())
{
	try {
		const auto interop = winrt::get_activation_factory<SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
		const HWND handle = reinterpret_cast<HWND>(window->winId());
		winrt::check_hresult(interop->GetForWindow(handle, winrt::guid_of<SystemMediaTransportControls>(),
			winrt::put_abi(m_state->controls)));
		SystemMediaTransportControls &controls = m_state->controls;
		controls.IsEnabled(true);
		controls.IsPlayEnabled(true);
		controls.IsPauseEnabled(true);
		controls.IsStopEnabled(true);
		controls.IsNextEnabled(true);
		controls.IsPreviousEnabled(true);
		controls.PlaybackStatus(MediaPlaybackStatus::Stopped);
		// Both events arrive on a Windows thread pool thread; the signals are emitted on this object's thread.
		m_state->buttonToken = controls.ButtonPressed([this](const SystemMediaTransportControls &,
				const SystemMediaTransportControlsButtonPressedEventArgs &arguments) {
			const SystemMediaTransportControlsButton button = arguments.Button();
			QMetaObject::invokeMethod(this, [this, button]() {
				switch (button) {
				case SystemMediaTransportControlsButton::Play: emit playRequested(); break;
				case SystemMediaTransportControlsButton::Pause: emit pauseRequested(); break;
				case SystemMediaTransportControlsButton::Stop: emit stopRequested(); break;
				case SystemMediaTransportControlsButton::Next: emit nextRequested(); break;
				case SystemMediaTransportControlsButton::Previous: emit previousRequested(); break;
				default: break;
				}
			}, Qt::QueuedConnection);
		});
		m_state->seekToken = controls.PlaybackPositionChangeRequested([this](const SystemMediaTransportControls &,
				const PlaybackPositionChangeRequestedEventArgs &arguments) {
			const qint64 position = std::chrono::duration_cast<std::chrono::milliseconds>(arguments.RequestedPlaybackPosition()).count();
			QMetaObject::invokeMethod(this, [this, position]() { emit seekRequested(position); }, Qt::QueuedConnection);
		});
	} catch (const winrt::hresult_error &error) {
		m_failure = QString::fromWCharArray(error.message().c_str());
		m_state->controls = nullptr;
	}
}

MediaControls::~MediaControls()
{
	if (!m_state->controls)
		return;
	m_state->controls.ButtonPressed(m_state->buttonToken);
	m_state->controls.PlaybackPositionChangeRequested(m_state->seekToken);
	m_state->controls.IsEnabled(false);
}

bool MediaControls::isReady() const
{
	return bool(m_state->controls);
}

QString MediaControls::failure() const
{
	return m_failure;
}

void MediaControls::setPlaying(bool playing)
{
	if (!m_state->controls)
		return;
	m_state->controls.PlaybackStatus(playing ? MediaPlaybackStatus::Playing : MediaPlaybackStatus::Paused);
	m_state->controls.PlaybackRate(kNormalRate);
}

void MediaControls::setTrack(const QString &title, const QString &artist, const QString &album, const QImage &cover)
{
	if (!m_state->controls)
		return;
	auto updater = m_state->controls.DisplayUpdater();
	updater.ClearAll();
	updater.Type(MediaPlaybackType::Music);
	auto music = updater.MusicProperties();
	music.Title(toHString(title));
	music.Artist(toHString(artist));
	music.AlbumTitle(toHString(album));
	updater.Update();
	if (cover.isNull())
		return;
	QByteArray png;
	QBuffer buffer(&png);
	buffer.open(QIODevice::WriteOnly);
	cover.scaled(kCoverSize, kCoverSize, Qt::KeepAspectRatio, Qt::SmoothTransformation).save(&buffer, "PNG");
	InMemoryRandomAccessStream stream;
	DataWriter writer(stream);
	writer.WriteBytes(winrt::array_view<const uint8_t>(reinterpret_cast<const uint8_t *>(png.constData()),
		reinterpret_cast<const uint8_t *>(png.constData()) + png.size()));
	// Not waited for: blocking on an async operation is not allowed on the GUI thread.
	writer.StoreAsync().Completed([stream, writer, updater](const auto &, const auto &) mutable {
		writer.DetachStream();
		stream.Seek(0);
		updater.Thumbnail(RandomAccessStreamReference::CreateFromStream(stream));
		updater.Update();
	});
}

void MediaControls::setTimeline(qint64 positionMs, qint64 durationMs)
{
	if (!m_state->controls)
		return;
	SystemMediaTransportControlsTimelineProperties timeline;
	timeline.StartTime(toTimeSpan(0));
	timeline.MinSeekTime(toTimeSpan(0));
	timeline.EndTime(toTimeSpan(durationMs));
	timeline.MaxSeekTime(toTimeSpan(durationMs));
	timeline.Position(toTimeSpan(positionMs));
	m_state->controls.UpdateTimelineProperties(timeline);
}
