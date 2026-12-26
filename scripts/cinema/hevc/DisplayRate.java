package com.godot.game;

import android.app.Activity;
import android.view.Display;
import android.view.Window;
import android.view.WindowManager;

// Window-scoped hint only. The system can reduce the rate for thermal or power limits.
public final class DisplayRate {
    // Keep Display.Mode[] on the Java side of the Godot bridge.
    public static String rates(Activity activity) {
        Display display = activity.getWindowManager().getDefaultDisplay();
        if (display == null) return "";
        Display.Mode current = display.getMode();
        StringBuilder values = new StringBuilder();
        for (Display.Mode mode : display.getSupportedModes()) {
            if (mode.getPhysicalWidth() == current.getPhysicalWidth()
                    && mode.getPhysicalHeight() == current.getPhysicalHeight()) {
                values.append(mode.getRefreshRate()).append(',');
            }
        }
        return values.toString();
    }

    public static void request(Activity activity, int fps) {
        activity.runOnUiThread(() -> {
            if (activity.isFinishing() || activity.isDestroyed()) return;
            Window window = activity.getWindow();
            WindowManager.LayoutParams params = window.getAttributes();
            float preferred = fps > 60 ? fps : 0;
            if (params.preferredRefreshRate != preferred) {
                params.preferredRefreshRate = preferred;
                window.setAttributes(params);
            }
        });
    }
}
