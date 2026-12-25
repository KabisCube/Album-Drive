package org.albumdrive;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageInstaller;
import android.os.Build;
import android.widget.Toast;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

/**
 * The Python app's AppUpdates install, called through JNI: the app (app_updates.cpp) downloads the release's APK and
 * hands its file here, which streams it into an install session and commits it; Android's installer then asks the
 * user to confirm (and refuses an APK not signed like the installed app).
 */
public final class AppUpdates {
	private static final String INSTALL_STATUS = "org.albumdrive.INSTALL_STATUS";
	private static final int CHUNK_BYTES = 65536;
	private static Activity activity;

	private AppUpdates() {
	}

	static synchronized void start(Activity owner) {
		if (activity != null) {
			return;
		}
		activity = owner;
		listenForInstallStatus(owner);
	}

	/** Called from the app on its own thread: empty when the installer took the APK, else what went wrong. */
	public static String install(String path) {
		if (activity == null) {
			return "The installer is not ready.";
		}
		PackageInstaller installer = activity.getPackageManager().getPackageInstaller();
		int sessionId;
		try {
			sessionId = installer.createSession(
					new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL));
		} catch (IOException | RuntimeException failure) {
			return String.valueOf(failure.getMessage());
		}
		try (PackageInstaller.Session session = installer.openSession(sessionId)) {
			java.io.File file = new java.io.File(path);
			try (InputStream download = new FileInputStream(file);
					OutputStream apk = session.openWrite("update.apk", 0, file.length())) {
				byte[] buffer = new byte[CHUNK_BYTES];
				int count;
				while ((count = download.read(buffer)) >= 0) {
					apk.write(buffer, 0, count);
				}
				session.fsync(apk);
			}
			Intent status = new Intent(INSTALL_STATUS).setPackage(activity.getPackageName());
			PendingIntent result = PendingIntent.getBroadcast(activity, sessionId, status,
					PendingIntent.FLAG_MUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
			session.commit(result.getIntentSender());
		} catch (IOException | RuntimeException failure) {
			installer.abandonSession(sessionId);
			return String.valueOf(failure.getMessage());
		}
		return "";
	}

	private static void listenForInstallStatus(final Activity owner) {
		BroadcastReceiver receiver = new BroadcastReceiver() {
			@Override
			public void onReceive(Context context, Intent intent) {
				int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
				if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
					Intent confirm = intent.getParcelableExtra(Intent.EXTRA_INTENT);
					if (confirm != null) {
						confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
						owner.startActivity(confirm);
					}
				} else if (status != PackageInstaller.STATUS_SUCCESS
						&& status != PackageInstaller.STATUS_FAILURE_ABORTED) {
					String message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
					Toast.makeText(owner, "Update failed: " + message, Toast.LENGTH_LONG).show();
				}
			}
		};
		IntentFilter filter = new IntentFilter(INSTALL_STATUS);
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			owner.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED);
		} else {
			owner.registerReceiver(receiver, filter);
		}
	}
}
