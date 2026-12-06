package org.albumdrive;

/*
 * Answers app_updates.py over a local socket, since Qt for Python has no JNI bindings on Android.
 * "fetch <url>" replies "ok" and the page. "install <url>" streams the APK into an install session,
 * replying "progress <percent>" lines and then "ready", and Android's installer asks the user to confirm.
 * Failures reply "error <message>".
 */

import android.app.Activity;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageInstaller;
import android.net.LocalServerSocket;
import android.net.LocalSocket;
import android.os.Build;
import android.widget.Toast;
import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;

final class AppUpdates {
	private static final String SOCKET_NAME = "albumdrive-updates";
	private static final String INSTALL_STATUS = "org.albumdrive.INSTALL_STATUS";
	private static final String USER_AGENT = "Album-Drive-updater";
	private static final int TIMEOUT_MILLISECONDS = 30000;
	private static final int CHUNK_BYTES = 65536;
	private static final int FULL_PERCENT = 100;
	private static boolean started;

	private AppUpdates() {
	}

	static synchronized void start(final Activity activity) {
		if (started) {
			return;
		}
		started = true;
		listenForInstallStatus(activity);
		Thread listener = new Thread(new Runnable() {
			@Override
			public void run() {
				try (LocalServerSocket server = new LocalServerSocket(SOCKET_NAME)) {
					while (true) {
						try (LocalSocket client = server.accept()) {
							answer(activity, client);
						} catch (IOException disconnected) {
							continue;
						}
					}
				} catch (IOException unavailable) {
					return;
				}
			}
		});
		listener.setDaemon(true);
		listener.start();
	}

	private static void answer(Activity activity, LocalSocket client) throws IOException {
		BufferedReader requests = new BufferedReader(
				new InputStreamReader(client.getInputStream(), StandardCharsets.UTF_8));
		OutputStream replies = client.getOutputStream();
		String request = requests.readLine();
		if (request == null) {
			return;
		}
		String[] parts = request.split(" ", 2);
		try {
			if (parts.length < 2) {
				throw new IOException("Unknown request");
			} else if (parts[0].equals("fetch")) {
				fetch(parts[1], replies);
			} else if (parts[0].equals("install")) {
				install(activity, parts[1], replies);
			} else {
				throw new IOException("Unknown request");
			}
		} catch (IOException | RuntimeException failure) {
			send(replies, "error " + failure.getMessage());
		}
	}

	private static HttpURLConnection open(String address) throws IOException {
		HttpURLConnection connection = (HttpURLConnection) new URL(address).openConnection();
		connection.setRequestProperty("User-Agent", USER_AGENT);
		connection.setConnectTimeout(TIMEOUT_MILLISECONDS);
		connection.setReadTimeout(TIMEOUT_MILLISECONDS);
		int code = connection.getResponseCode();
		if (code != HttpURLConnection.HTTP_OK) {
			connection.disconnect();
			throw new IOException("GitHub answered " + code);
		}
		return connection;
	}

	private static void fetch(String address, OutputStream replies) throws IOException {
		HttpURLConnection connection = open(address);
		ByteArrayOutputStream page = new ByteArrayOutputStream();
		try (InputStream body = connection.getInputStream()) {
			byte[] buffer = new byte[CHUNK_BYTES];
			int count;
			while ((count = body.read(buffer)) >= 0) {
				page.write(buffer, 0, count);
			}
		} finally {
			connection.disconnect();
		}
		send(replies, "ok");
		page.writeTo(replies);
		replies.flush();
	}

	private static void install(Activity activity, String address, OutputStream replies) throws IOException {
		HttpURLConnection connection = open(address);
		long size = connection.getContentLengthLong();
		PackageInstaller installer = activity.getPackageManager().getPackageInstaller();
		int sessionId = installer.createSession(
				new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL));
		try (PackageInstaller.Session session = installer.openSession(sessionId)) {
			try (InputStream download = connection.getInputStream();
					OutputStream apk = session.openWrite("update.apk", 0, size)) {
				byte[] buffer = new byte[CHUNK_BYTES];
				long done = 0;
				long shownPercent = -1;
				int count;
				while ((count = download.read(buffer)) >= 0) {
					apk.write(buffer, 0, count);
					done += count;
					long percent = size > 0 ? done * FULL_PERCENT / size : shownPercent;
					if (percent != shownPercent) {
						send(replies, "progress " + percent);
						shownPercent = percent;
					}
				}
				session.fsync(apk);
			}
			Intent status = new Intent(INSTALL_STATUS).setPackage(activity.getPackageName());
			PendingIntent result = PendingIntent.getBroadcast(activity, sessionId, status,
					PendingIntent.FLAG_MUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
			session.commit(result.getIntentSender());
		} catch (IOException | RuntimeException failure) {
			installer.abandonSession(sessionId);
			throw failure;
		} finally {
			connection.disconnect();
		}
		send(replies, "ready");
	}

	private static void listenForInstallStatus(final Activity activity) {
		BroadcastReceiver receiver = new BroadcastReceiver() {
			@Override
			public void onReceive(Context context, Intent intent) {
				int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
				if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
					Intent confirm = intent.getParcelableExtra(Intent.EXTRA_INTENT);
					if (confirm != null) {
						confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
						activity.startActivity(confirm);
					}
				} else if (status != PackageInstaller.STATUS_SUCCESS
						&& status != PackageInstaller.STATUS_FAILURE_ABORTED) {
					String message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
					Toast.makeText(activity, "Update failed: " + message, Toast.LENGTH_LONG).show();
				}
			}
		};
		IntentFilter filter = new IntentFilter(INSTALL_STATUS);
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED);
		} else {
			activity.registerReceiver(receiver, filter);
		}
	}

	private static void send(OutputStream replies, String line) throws IOException {
		replies.write((line + "\n").getBytes(StandardCharsets.UTF_8));
		replies.flush();
	}
}
