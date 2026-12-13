// The Android side of the media keys test, built like qt-audio-android-test's MediaService (and Album Drive's
// packaging/android/PlaybackService.java): a foreground service of type mediaPlayback with a MediaSession,
// audio focus and a media notification. On top of that it reports every media button event the session gets
// (the raw key event, before MediaSession's own handling turns it into onPlay, onPause, ...), so the log
// shows which buttons arrive, from which device, and whether one press arrives once.
//   C++ -> Java: start(), stop(), update() (static methods, called through QJniObject)
//   Java -> C++: nativeCommand() (registered by the C++ side with QJniEnvironment::registerNativeMethods)
package org.albumdrive.mediakeystest;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.ServiceInfo;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaMetadata;
import android.media.session.MediaSession;
import android.media.session.PlaybackState;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.view.InputDevice;
import android.view.KeyEvent;

public class MediaService extends Service {
	private static final String CHANNEL_ID = "playback";
	private static final int NOTIFICATION_ID = 1;
	private static final long SESSION_ACTIONS = PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE
			| PlaybackState.ACTION_PLAY_PAUSE | PlaybackState.ACTION_SKIP_TO_NEXT
			| PlaybackState.ACTION_SKIP_TO_PREVIOUS | PlaybackState.ACTION_STOP
			| PlaybackState.ACTION_FAST_FORWARD | PlaybackState.ACTION_REWIND | PlaybackState.ACTION_SEEK_TO;
	private static final float PLAYING_SPEED = 1.0f;
	private static final float PAUSED_SPEED = 0.0f;
	private static final int NO_DEVICE = -1;

	// The latest state from C++, kept here so a service that starts later can publish it at once.
	private static String title = "";
	private static boolean playing = false;
	private static long positionMs = 0;
	private static long durationMs = 0;
	private static MediaService running = null;
	private static final Handler mainThread = new Handler(Looper.getMainLooper());

	private MediaSession session;
	private AudioManager audioManager;
	private AudioFocusRequest focusRequest;
	private final BroadcastReceiver systemEvents = new BroadcastReceiver() {
		@Override
		public void onReceive(Context context, Intent intent) {
			String action = intent.getAction();
			if (AudioManager.ACTION_AUDIO_BECOMING_NOISY.equals(action))
				nativeCommand("noisy");
			else if (Intent.ACTION_SCREEN_OFF.equals(action))
				nativeCommand("screen:off");
			else if (Intent.ACTION_SCREEN_ON.equals(action))
				nativeCommand("screen:on");
		}
	};

	// Implemented in C++ (media_session.cpp). Commands: play, pause, stop, next, previous, fast-forward, rewind,
	// seek:<ms>, button:<key event description>, forwarded:<key event description>, noisy, screen:<on|off>, focus:<change>, focus-request:<result>,
	// service:started, service:stopped.
	public static native void nativeCommand(String command);

	public static void start(Context context) {
		context.startForegroundService(new Intent(context, MediaService.class));
	}

	public static void stop(Context context) {
		context.stopService(new Intent(context, MediaService.class));
	}

	public static void update(String newTitle, boolean isPlaying, long newPositionMs, long newDurationMs) {
		mainThread.post(() -> {
			title = newTitle;
			playing = isPlaying;
			positionMs = newPositionMs;
			durationMs = newDurationMs;
			if (running != null)
				running.publish();
		});
	}

	// From MediaKeysActivity (keys=forward): a media key the window got, handed to the session as if Android
	// had sent it there. Returns false while the service is not running, so the key goes to Qt instead.
	public static boolean forward(KeyEvent key) {
		if (running == null)
			return false;
		nativeCommand("forwarded:" + describe(key));
		return running.session.getController().dispatchMediaButtonEvent(key);
	}

	// One line for a media button: the key, down or up, the repeat count, and the device it came from.
	// Bluetooth and system dispatch (adb's "cmd media_session dispatch") usually have no input device.
	private static String describe(KeyEvent key) {
		String action = key.getAction() == KeyEvent.ACTION_DOWN ? "down" : key.getAction() == KeyEvent.ACTION_UP ? "up" : "other";
		InputDevice device = key.getDevice();
		String source = device != null ? device.getName() : (key.getDeviceId() == NO_DEVICE ? "no device" : "device " + key.getDeviceId());
		return KeyEvent.keyCodeToString(key.getKeyCode()) + " " + action + " repeat=" + key.getRepeatCount()
				+ " from=" + source;
	}

	@Override
	public void onCreate() {
		super.onCreate();
		getSystemService(NotificationManager.class).createNotificationChannel(
				new NotificationChannel(CHANNEL_ID, "Playback", NotificationManager.IMPORTANCE_LOW));

		session = new MediaSession(this, "MediaKeysTest");
		session.setCallback(new MediaSession.Callback() {
			@Override
			public boolean onMediaButtonEvent(Intent intent) {
				// The typed getParcelableExtra needs Android 13; this form works on every version Qt supports.
				@SuppressWarnings("deprecation")
				KeyEvent key = intent.getParcelableExtra(Intent.EXTRA_KEY_EVENT);
				nativeCommand("button:" + (key != null ? describe(key) : "no key event"));
				// MediaSession's own handling: play/pause by the current state, headset hook taps, and so on.
				return super.onMediaButtonEvent(intent);
			}
			@Override public void onPlay() { nativeCommand("play"); }
			@Override public void onPause() { nativeCommand("pause"); }
			@Override public void onStop() { nativeCommand("stop"); }
			@Override public void onSkipToNext() { nativeCommand("next"); }
			@Override public void onSkipToPrevious() { nativeCommand("previous"); }
			@Override public void onFastForward() { nativeCommand("fast-forward"); }
			@Override public void onRewind() { nativeCommand("rewind"); }
			@Override public void onSeekTo(long position) { nativeCommand("seek:" + position); }
		});
		session.setActive(true);

		IntentFilter filter = new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY);
		filter.addAction(Intent.ACTION_SCREEN_OFF);
		filter.addAction(Intent.ACTION_SCREEN_ON);
		registerReceiver(systemEvents, filter);

		audioManager = getSystemService(AudioManager.class);
		focusRequest = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
				.setAudioAttributes(new AudioAttributes.Builder()
						.setUsage(AudioAttributes.USAGE_MEDIA)
						.setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
						.build())
				.setOnAudioFocusChangeListener(change -> nativeCommand("focus:" + change))
				.build();
		nativeCommand("focus-request:" + audioManager.requestAudioFocus(focusRequest));

		startForeground(NOTIFICATION_ID, buildNotification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK);
		running = this;
		publish();
		nativeCommand("service:started");
	}

	@Override
	public int onStartCommand(Intent intent, int flags, int startId) {
		return START_NOT_STICKY;
	}

	@Override
	public void onDestroy() {
		running = null;
		unregisterReceiver(systemEvents);
		audioManager.abandonAudioFocusRequest(focusRequest);
		session.setActive(false);
		session.release();
		nativeCommand("service:stopped");
		super.onDestroy();
	}

	@Override
	public IBinder onBind(Intent intent) {
		return null;
	}

	private void publish() {
		session.setMetadata(new MediaMetadata.Builder()
				.putString(MediaMetadata.METADATA_KEY_TITLE, title)
				.putString(MediaMetadata.METADATA_KEY_ARTIST, "Media keys test")
				.putLong(MediaMetadata.METADATA_KEY_DURATION, durationMs)
				.build());
		session.setPlaybackState(new PlaybackState.Builder()
				.setActions(SESSION_ACTIONS)
				.setState(playing ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED, positionMs,
						playing ? PLAYING_SPEED : PAUSED_SPEED)
				.build());
		getSystemService(NotificationManager.class).notify(NOTIFICATION_ID, buildNotification());
	}

	private Notification buildNotification() {
		Intent openApp = getPackageManager().getLaunchIntentForPackage(getPackageName());
		PendingIntent contentIntent = PendingIntent.getActivity(this, 0, openApp,
				PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
		return new Notification.Builder(this, CHANNEL_ID)
				.setSmallIcon(android.R.drawable.ic_media_play)
				.setContentTitle(title)
				.setContentText("Media keys test")
				.setContentIntent(contentIntent)
				.setOngoing(true)
				.setStyle(new Notification.MediaStyle().setMediaSession(session.getSessionToken()))
				.build();
	}
}
