// Qt's activity, plus the option keys=forward: media keys that reach the window (the app is in front) go
// straight to the MediaSession instead of to Qt. Tried on the RG556 (Android 13), 2026-12-13: without this, a
// media key sent to the window in front reaches only Qt and never the session, even when QML leaves it
// unaccepted, and the headset hook key arrives in Qt as key 0 (Qt has no name for it).
package org.albumdrive.mediakeystest;

import android.os.Bundle;
import android.view.KeyEvent;
import org.qtproject.qt.android.bindings.QtActivity;

public class MediaKeysActivity extends QtActivity {
	private boolean forwardMediaKeys = false;

	@Override
	public void onCreate(Bundle savedInstanceState) {
		super.onCreate(savedInstanceState);
		String options = getIntent().getStringExtra("testOptions");
		forwardMediaKeys = options != null && (" " + options + " ").contains(" keys=forward ");
	}

	// The media keys, the same list "adb shell cmd media_session dispatch" accepts on the RG556.
	private static boolean isMediaKey(int keyCode) {
		switch (keyCode) {
		case KeyEvent.KEYCODE_MEDIA_PLAY:
		case KeyEvent.KEYCODE_MEDIA_PAUSE:
		case KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE:
		case KeyEvent.KEYCODE_MUTE:
		case KeyEvent.KEYCODE_HEADSETHOOK:
		case KeyEvent.KEYCODE_MEDIA_STOP:
		case KeyEvent.KEYCODE_MEDIA_NEXT:
		case KeyEvent.KEYCODE_MEDIA_PREVIOUS:
		case KeyEvent.KEYCODE_MEDIA_REWIND:
		case KeyEvent.KEYCODE_MEDIA_RECORD:
		case KeyEvent.KEYCODE_MEDIA_FAST_FORWARD:
			return true;
		default:
			return false;
		}
	}

	@Override
	public boolean dispatchKeyEvent(KeyEvent event) {
		if (forwardMediaKeys && isMediaKey(event.getKeyCode()) && MediaService.forward(event))
			return true;
		return super.dispatchKeyEvent(event);
	}
}
