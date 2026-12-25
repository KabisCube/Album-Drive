package org.albumdrive;

import android.app.Activity;
import android.graphics.Insets;
import android.graphics.Path;
import android.graphics.Rect;
import android.graphics.RectF;
import android.os.Build;
import android.view.DisplayCutout;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import android.view.WindowInsets;
import java.util.ArrayList;
import java.util.List;

// Keeps the app clear of the camera hole itself rather than of the whole cutout strip (the user's request: in landscape
// the app sat a status bar's depth from the screen's edge, far from the small hole). Qt's root view takes margins of the
// system bars and the display cutout's insets, which Android gives as the depth of the status bar wherever the hole is.
// After Qt sets them, the cutout's side is narrowed to the hole's own outline (DisplayCutout.getCutoutPath), never
// past the system bars there. Only margins Qt has set are changed: where it leaves the window's insets to Android
// (not edge to edge) they stay none.
final class CutoutRoom {
	private static final String QT_ROOT_LAYOUT = "org.qtproject.qt.android.QtRootLayout";
	// DisplayCutout.getCutoutPath.
	private static final int CUTOUT_PATH_SDK = 31;
	// WindowInsets.getInsets and WindowInsets.Type.
	private static final int INSETS_TYPES_SDK = 30;

	private CutoutRoom() {
	}

	static void start(Activity activity) {
		if (Build.VERSION.SDK_INT < INSETS_TYPES_SDK)
			return;
		final View decor = activity.getWindow().getDecorView();
		// Qt adds its root view once it starts; it is looked for after each layout until it is there.
		decor.getViewTreeObserver().addOnGlobalLayoutListener(new ViewTreeObserver.OnGlobalLayoutListener() {
			@Override
			public void onGlobalLayout() {
				View root = findQtRoot(decor);
				if (root == null)
					return;
				decor.getViewTreeObserver().removeOnGlobalLayoutListener(this);
				// Qt sets its margins again whenever the insets change (a turn of the screen, the bars), which moves
				// the view: they are narrowed again after each such layout, once it is done.
				root.addOnLayoutChangeListener((view, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom)
						-> view.post(() -> narrow(view)));
				narrow(root);
			}
		});
	}

	private static View findQtRoot(View view) {
		if (view.getClass().getName().equals(QT_ROOT_LAYOUT))
			return view;
		if (!(view instanceof ViewGroup))
			return null;
		ViewGroup group = (ViewGroup) view;
		for (int index = 0; index < group.getChildCount(); ++index) {
			View found = findQtRoot(group.getChildAt(index));
			if (found != null)
				return found;
		}
		return null;
	}

	private static void narrow(View root) {
		if (!(root.getLayoutParams() instanceof ViewGroup.MarginLayoutParams))
			return;
		WindowInsets insets = root.getRootWindowInsets();
		if (insets == null)
			return;
		ViewGroup.MarginLayoutParams margins = (ViewGroup.MarginLayoutParams) root.getLayoutParams();
		// QtRootLayout.onApplyWindowInsets's margins: the system bars and the display cutout.
		Insets qtMargins = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
		if (margins.leftMargin != qtMargins.left || margins.topMargin != qtMargins.top
				|| margins.rightMargin != qtMargins.right || margins.bottomMargin != qtMargins.bottom
				|| qtMargins.equals(Insets.NONE))
			return;
		Insets room = holeRoom(insets, root.getRootView().getWidth(), root.getRootView().getHeight());
		if (!room.equals(qtMargins)) {
			margins.setMargins(room.left, room.top, room.right, room.bottom);
			root.setLayoutParams(margins);
		}
	}

	// The system bars, and each hole's outline from the screen's nearest edge where it goes deeper than they do.
	private static Insets holeRoom(WindowInsets insets, int width, int height) {
		Insets bars = insets.getInsets(WindowInsets.Type.systemBars());
		int left = bars.left;
		int top = bars.top;
		int right = bars.right;
		int bottom = bars.bottom;
		DisplayCutout cutout = insets.getDisplayCutout();
		if (cutout == null)
			return bars;
		for (RectF hole : holes(cutout)) {
			float fromLeft = hole.right;
			float fromTop = hole.bottom;
			float fromRight = width - hole.left;
			float fromBottom = height - hole.top;
			float nearest = Math.min(Math.min(fromLeft, fromTop), Math.min(fromRight, fromBottom));
			if (nearest == fromLeft)
				left = Math.max(left, (int) Math.ceil(fromLeft));
			else if (nearest == fromTop)
				top = Math.max(top, (int) Math.ceil(fromTop));
			else if (nearest == fromRight)
				right = Math.max(right, (int) Math.ceil(fromRight));
			else
				bottom = Math.max(bottom, (int) Math.ceil(fromBottom));
		}
		return Insets.of(left, top, right, bottom);
	}

	// The holes' own outlines where Android gives them, otherwise the bounding rects (which may reach deeper).
	private static List<RectF> holes(DisplayCutout cutout) {
		List<RectF> holes = new ArrayList<>();
		if (Build.VERSION.SDK_INT >= CUTOUT_PATH_SDK) {
			Path path = cutout.getCutoutPath();
			if (path != null && !path.isEmpty()) {
				RectF bounds = new RectF();
				path.computeBounds(bounds, true);
				holes.add(bounds);
				return holes;
			}
		}
		for (Rect rect : cutout.getBoundingRects())
			holes.add(new RectF(rect));
		return holes;
	}
}
