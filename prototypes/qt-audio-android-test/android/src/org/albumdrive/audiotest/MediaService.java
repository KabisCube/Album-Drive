// The Android side of the audio test, modelled on Album Drive's packaging/android/PlaybackService.java:
// a foreground service of type mediaPlayback that holds a partial wake lock and audio focus, publishes a
// MediaSession (lock screen and notification controls), and reports headphones being unplugged.
// Unlike the app, it talks to the C++ player directly over JNI instead of a local socket:
//   C++ -> Java: start(), stop(), update() (static methods, called through QJniObject)
//   Java -> C++: nativeCommand() (registered by the C++ side with QJniEnvironment::registerNativeMethods)
package org.albumdrive.audiotest;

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
import android.os.PowerManager;

public class MediaService extends Service {
	private static final String CHANNEL_ID = "playback";
	private static final int NOTIFICATION_ID = 1;
	private static final long SESSION_ACTIONS = PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE
			| PlaybackState.ACTION_PLAY_PAUSE | PlaybackState.ACTION_SKIP_TO_NEXT
			| PlaybackState.ACTION_SKIP_TO_PREVIOUS | PlaybackState.ACTION_SEEK_TO;
	private static final float PLAYING_SPEED = 1.0f;
	private static final float PAUSED_SPEED = 0.0f;

	// The latest state from C++, kept here so a service that starts later can publish it at once.
	private static String title = "";
	private static boolean playing = false;
	private static long positionMs = 0;
	private static long durationMs = 0;
	private static MediaService running = null;
	private static final Handler mainThread = new Handler(Looper.getMainLooper());

	private MediaSession session;
	private PowerManager.WakeLock wakeLock;
	private AudioManager audioManager;
	private AudioFocusRequest focusRequest;
	private final BroadcastReceiver becomingNoisy = new BroadcastReceiver() {
		@Override
		public void onReceive(Context context, Intent intent) {
			nativeCommand("noisy");
		}
	};

	// Implemented in C++ (media_session.cpp). Commands: play, pause, next, previous, seek:<ms>, noisy,
	// focus:<AudioManager focus change>, service:started, service:stopped.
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

	@Override
	public void onCreate() {
		super.onCreate();
		NotificationManager notifications = getSystemService(NotificationManager.class);
		notifications.createNotificationChannel(
				new NotificationChannel(CHANNEL_ID, "Playback", NotificationManager.IMPORTANCE_LOW));

		wakeLock = getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "AudioTest:playback");
		wakeLock.acquire();

		session = new MediaSession(this, "AudioTest");
		session.setCallback(new MediaSession.Callback() {
			@Override public void onPlay() { nativeCommand("play"); }
			@Override public void onPause() { nativeCommand("pause"); }
			@Override public void onSkipToNext() { nativeCommand("next"); }
			@Override public void onSkipToPrevious() { nativeCommand("previous"); }
			@Override public void onSeekTo(long position) { nativeCommand("seek:" + position); }
		});
		session.setActive(true);

		registerReceiver(becomingNoisy, new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY));

		audioManager = getSystemService(AudioManager.class);
		focusRequest = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
				.setAudioAttributes(new AudioAttributes.Builder()
						.setUsage(AudioAttributes.USAGE_MEDIA)
						.setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
						.build())
				.setOnAudioFocusChangeListener(change -> nativeCommand("focus:" + change))
				.build();
		int focusResult = audioManager.requestAudioFocus(focusRequest);
		nativeCommand("focus-request:" + focusResult);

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
		unregisterReceiver(becomingNoisy);
		audioManager.abandonAudioFocusRequest(focusRequest);
		session.setActive(false);
		session.release();
		if (wakeLock.isHeld())
			wakeLock.release();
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
				.putString(MediaMetadata.METADATA_KEY_ARTIST, "Audio test")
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
				.setContentText("Audio test")
				.setContentIntent(contentIntent)
				.setOngoing(playing)
				.setStyle(new Notification.MediaStyle().setMediaSession(session.getSessionToken()))
				.build();
	}
}
