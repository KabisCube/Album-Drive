package org.albumdrive;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.Window;
import android.view.WindowInsetsController;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * The Python app's MediaBridge, called through JNI instead of a local socket: the app (DesktopMedia) hands over what is
 * playing as JSON and the system bars' colour, PlaybackService's button presses go back through command().
 */
public final class MediaBridge {
	private static final Handler main = new Handler(Looper.getMainLooper());
	private static final String NOTIFICATIONS_REQUESTED = "notificationsRequested";
	private static final int NOTIFICATIONS_REQUEST_CODE = 1008;
	// The bars' icons turn dark over a background lighter than this (the Python app's weighted brightness, 0-255).
	private static final double LIGHT_BACKGROUND_BRIGHTNESS = 150;
	private static final double RED_WEIGHT = 0.299;
	private static final double GREEN_WEIGHT = 0.587;
	private static final double BLUE_WEIGHT = 0.114;
	private static final int BARS_COLOUR_SET_BY_DECOR_SDK = 35;
	private static final int CONTRAST_ENFORCED_SDK = 29;
	private static final int INSETS_CONTROLLER_SDK = 30;
	private static Activity activity;
	private static Context context;
	private static JSONObject latest;

	private MediaBridge() {
	}

	/** Registered by the app (desktop_media.cpp): a button press, "seek" with its position in ms. */
	private static native void command(String name, long value);

	static void start(Activity owner) {
		activity = owner;
		context = owner.getApplicationContext();
	}

	static JSONObject latest() {
		return latest;
	}

	/** A command from the service or the session, as the Python app's socket line: "name" or "name value". */
	static void send(String line) {
		String[] parts = line.split(" ", 2);
		long value = 0;
		if (parts.length > 1) {
			try {
				value = Long.parseLong(parts[1]);
			} catch (NumberFormatException malformed) {
				value = 0;
			}
		}
		try {
			command(parts[0], value);
		} catch (UnsatisfiedLinkError notRegistered) {
			// The app has not started its media side yet.
		}
	}

	/** Called from the app on any thread: the state to show. */
	public static void receive(String update) {
		main.post(() -> apply(update));
	}

	/** Called from the app on any thread: the system bars' colour, as #rrggbb. */
	public static void setSystemBars(String name) {
		main.post(() -> paintSystemBars(name));
	}

	private static void apply(String update) {
		if (context == null) {
			return;
		}
		JSONObject state;
		try {
			state = new JSONObject(update);
		} catch (JSONException malformed) {
			return;
		}
		boolean stopped = "stopped".equals(state.optString("state"));
		latest = stopped ? null : state;
		PlaybackService service = PlaybackService.instance;
		if (stopped) {
			context.stopService(new Intent(context, PlaybackService.class));
		} else if (service != null) {
			service.update(state);
		} else {
			askForNotifications();
			try {
				context.startForegroundService(new Intent(context, PlaybackService.class));
			} catch (IllegalStateException notAllowedFromBackground) {
				latest = state;
			}
		}
	}

	/** Edge-to-edge Android shows the window background through transparent system bars, so match the theme. */
	private static void paintSystemBars(String name) {
		if (activity == null) {
			return;
		}
		int color;
		try {
			color = Color.parseColor(name);
		} catch (IllegalArgumentException malformed) {
			return;
		}
		boolean light = RED_WEIGHT * Color.red(color) + GREEN_WEIGHT * Color.green(color)
				+ BLUE_WEIGHT * Color.blue(color) > LIGHT_BACKGROUND_BRIGHTNESS;
		Window window = activity.getWindow();
		window.getDecorView().setBackgroundColor(color);
		if (Build.VERSION.SDK_INT < BARS_COLOUR_SET_BY_DECOR_SDK) {
			window.setStatusBarColor(color);
			window.setNavigationBarColor(color);
		}
		if (Build.VERSION.SDK_INT >= CONTRAST_ENFORCED_SDK) {
			window.setNavigationBarContrastEnforced(false);
			window.setStatusBarContrastEnforced(false);
		}
		if (Build.VERSION.SDK_INT >= INSETS_CONTROLLER_SDK) {
			WindowInsetsController bars = window.getInsetsController();
			if (bars != null) {
				int appearance = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
						| WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
				bars.setSystemBarsAppearance(light ? appearance : 0, appearance);
			}
		}
	}

	private static void askForNotifications() {
		if (activity == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU
				|| activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
				|| activity.getPreferences(Context.MODE_PRIVATE).getBoolean(NOTIFICATIONS_REQUESTED, false)) {
			return;
		}
		activity.getPreferences(Context.MODE_PRIVATE).edit().putBoolean(NOTIFICATIONS_REQUESTED, true).apply();
		activity.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, NOTIFICATIONS_REQUEST_CODE);
	}
}
