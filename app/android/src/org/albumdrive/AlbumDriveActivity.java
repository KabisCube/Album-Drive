package org.albumdrive;

import android.Manifest;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.Settings;
import android.view.WindowManager;
import org.qtproject.qt.android.bindings.QtActivity;

// The app's activity (packaging/android/AlbumDriveActivity.java of the Python app): on the first start it asks once
// for access to every file (Android 11 and later), or for reading shared storage before that, so the music folders
// can be read. It also hands itself to MediaBridge, which shows what is playing and paints the system bars, and to
// AppUpdates, which installs a downloaded update, and to CutoutRoom, which keeps the app clear of the camera hole alone.
public class AlbumDriveActivity extends QtActivity {
	private static final String STORAGE_REQUESTED = "storageRequested";
	private static final int STORAGE_REQUEST_CODE = 1007;
	private static final int ALL_FILES_ACCESS_SDK = 30;

	@Override
	public void onCreate(Bundle state) {
		super.onCreate(state);
		MediaBridge.start(this);
		AppUpdates.start(this);
		CutoutRoom.start(this);
		requestStorageOnce();
	}

	// The settings' Restart now (ui_scale.restart_app): the app's launch activity in a fresh task, then this process
	// ends, so Android starts the app again in a new one, which reads the newly saved settings as it starts.
	public static void restartApp(Context context) {
		Intent launch = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
		if (launch == null || launch.getComponent() == null)
			return;
		context.startActivity(Intent.makeRestartActivityTask(launch.getComponent()));
		Runtime.getRuntime().exit(0);
	}

	// KeyboardPan.setWindowPans: whether the window slides up to keep a focused field clear of the on-screen keyboard
	// (adjustPan), or stays put (adjustNothing) while the right-click menu keeps above the keyboard itself.
	public static void setKeyboardPans(Context context, boolean pans) {
		if (!(context instanceof Activity))
			return;
		Activity activity = (Activity) context;
		activity.runOnUiThread(() -> {
			int mode = activity.getWindow().getAttributes().softInputMode;
			int adjust = pans ? WindowManager.LayoutParams.SOFT_INPUT_ADJUST_PAN
					: WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING;
			activity.getWindow().setSoftInputMode((mode & ~WindowManager.LayoutParams.SOFT_INPUT_MASK_ADJUST) | adjust);
		});
	}

	private void requestStorageOnce() {
		if (Build.VERSION.SDK_INT >= ALL_FILES_ACCESS_SDK) {
			if (Environment.isExternalStorageManager() || getPreferences(MODE_PRIVATE).getBoolean(STORAGE_REQUESTED, false))
				return;
			getPreferences(MODE_PRIVATE).edit().putBoolean(STORAGE_REQUESTED, true).apply();
			Intent access = new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
					Uri.parse("package:" + getPackageName()));
			try {
				startActivity(access);
			} catch (ActivityNotFoundException unavailable) {
				startActivity(new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION));
			}
		} else if (checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
			requestPermissions(new String[]{Manifest.permission.READ_EXTERNAL_STORAGE}, STORAGE_REQUEST_CODE);
		}
	}
}
