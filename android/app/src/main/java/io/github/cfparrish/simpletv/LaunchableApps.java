package io.github.cfparrish.simpletv;

import android.content.Context;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.drawable.AdaptiveIconDrawable;
import android.graphics.drawable.Drawable;
import android.os.Build;

import java.io.ByteArrayOutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * The installed TV apps: every Leanback launch activity with its label, when
 * its package was last updated, and whether it publishes a banner and an
 * icon (for Diagnostics). An app's picture is its own icon, drawn on request
 * the way Google TV's apps row draws it.
 */
final class LaunchableApps {
    private final Context context;

    LaunchableApps(Context context) {
        this.context = context;
    }

    List<Map<String, Object>> getLaunchableApps() {
        PackageManager manager = context.getPackageManager();
        Intent query = new Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LEANBACK_LAUNCHER);
        List<ResolveInfo> resolved = manager.queryIntentActivities(query, 0);
        List<Map<String, Object>> apps = new ArrayList<>();
        Set<String> seen = new HashSet<>();

        for (ResolveInfo info : resolved) {
            ActivityInfo activity = info.activityInfo;
            if (activity == null || activity.packageName == null) continue;
            if (context.getPackageName().equals(activity.packageName)) continue;
            if (!seen.add(activity.packageName)) continue;

            Map<String, Object> app = new HashMap<>();
            app.put("packageName", activity.packageName);
            app.put("activityName", activity.name);
            app.put("label", String.valueOf(info.loadLabel(manager)));
            app.put("hasBanner", activity.getBannerResource() != 0);
            app.put("hasIcon", info.getIconResource() != 0);
            app.put("updatedAt", updatedAt(manager, activity.packageName));
            apps.add(app);
        }

        // Google TV's home screen has no Leanback launch activity: it is
        // listed by the Home activity it exports, so the Apps row can offer
        // the way back to it.
        ResolveInfo googleTv = manager.resolveActivity(SystemLaunches.googleTvHome(), 0);
        if (googleTv != null && googleTv.activityInfo != null
                && seen.add(googleTv.activityInfo.packageName)) {
            Map<String, Object> app = new HashMap<>();
            app.put("packageName", googleTv.activityInfo.packageName);
            app.put("activityName", googleTv.activityInfo.name);
            app.put("label", String.valueOf(googleTv.loadLabel(manager)));
            app.put("hasBanner", googleTv.activityInfo.getBannerResource() != 0);
            app.put("hasIcon", googleTv.getIconResource() != 0);
            app.put("updatedAt", updatedAt(manager, googleTv.activityInfo.packageName));
            apps.add(app);
        }

        apps.sort((left, right) -> String.valueOf(left.get("label"))
                .compareToIgnoreCase(String.valueOf(right.get("label"))));
        return apps;
    }

    /** When the package was last installed or updated, so a new icon is drawn after an update. */
    private static long updatedAt(PackageManager manager, String packageName) {
        try {
            return manager.getPackageInfo(packageName, 0).lastUpdateTime;
        } catch (PackageManager.NameNotFoundException gone) {
            return 0;
        }
    }

    /**
     * The icon of [packageName]'s TV launch activity (or Google TV's home)
     * as a square PNG of [size] pixels, or null when the package has none.
     * An adaptive icon's two layers are drawn so their visible middle fills
     * the square, as Google TV draws them before cutting the circle; Dart
     * cuts the circle. An older icon that is a tile (a square, rounded square
     * or disc filling most of its box, as HBO Max, Apple TV, Peacock and
     * Paramount+ ship) is drawn edge to edge on its own colour, so its circle
     * is full like Google TV's; any other older icon sits whole on white,
     * small enough to fit inside the circle. Only packages this class lists
     * are drawn.
     */
    byte[] getAppIcon(String packageName, int size) {
        if (packageName == null || packageName.isBlank() || size < 16 || size > 512) return null;
        PackageManager manager = context.getPackageManager();
        ResolveInfo info = null;
        List<ResolveInfo> launches = manager.queryIntentActivities(
                new Intent(Intent.ACTION_MAIN)
                        .addCategory(Intent.CATEGORY_LEANBACK_LAUNCHER)
                        .setPackage(packageName),
                0);
        if (!launches.isEmpty()) {
            info = launches.get(0);
        } else if (SystemLaunches.GOOGLE_TV_HOME_PACKAGE.equals(packageName)) {
            info = manager.resolveActivity(SystemLaunches.googleTvHome(), 0);
        }
        // No icon anywhere (activity or application): loadIcon would hand
        // back Android's generic one, so say so and let Dart draw the initial.
        if (info == null || info.getIconResource() == 0) return null;
        Drawable icon = info.loadIcon(manager);
        if (icon == null) return null;

        Bitmap bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888);
        try {
            Canvas canvas = new Canvas(bitmap);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                    && icon instanceof AdaptiveIconDrawable adaptive) {
                // The layers are 108 units with the icon in the middle 72.
                int extra = Math.round(size * 18f / 72f);
                Rect layers = new Rect(-extra, -extra, size + extra, size + extra);
                for (Drawable layer : new Drawable[] {adaptive.getBackground(), adaptive.getForeground()}) {
                    if (layer == null) continue;
                    layer.setBounds(layers);
                    layer.draw(canvas);
                }
            } else {
                drawOlderIcon(icon, canvas, size);
            }
            ByteArrayOutputStream png = new ByteArrayOutputStream();
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, png);
            return png.toByteArray();
        } finally {
            bitmap.recycle();
        }
    }

    private static void drawOlderIcon(Drawable icon, Canvas canvas, int size) {
        Bitmap whole = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888);
        try {
            icon.setBounds(0, 0, size, size);
            icon.draw(new Canvas(whole));
            Paint smooth = new Paint(Paint.FILTER_BITMAP_FLAG | Paint.ANTI_ALIAS_FLAG);
            Rect tile = tileOf(whole);
            if (tile != null) {
                // The tile's own colour, taken just inside its left edge,
                // fills anything its rounded corners leave clear.
                int ground = whole.getPixel(tile.left + Math.max(1, tile.width() / 25), tile.centerY());
                canvas.drawColor(ground | 0xFF000000);
                canvas.drawBitmap(whole, tile, new Rect(0, 0, size, size), smooth);
            } else {
                canvas.drawColor(Color.WHITE);
                int inset = Math.round(size * 0.16f);
                canvas.drawBitmap(whole, null, new Rect(inset, inset, size - inset, size - inset), smooth);
            }
        } finally {
            whole.recycle();
        }
    }

    /**
     * The opaque box of an icon that is a tile, or null for a mark on a
     * clear ground: the box must be nearly square and fill at least seven
     * tenths of the icon each way, and the tile solid at its middle and
     * along both midlines near its edges.
     */
    private static Rect tileOf(Bitmap whole) {
        int width = whole.getWidth();
        int height = whole.getHeight();
        int[] pixels = new int[width * height];
        whole.getPixels(pixels, 0, width, 0, 0, width, height);
        int left = width, top = height, right = -1, bottom = -1;
        for (int y = 0; y < height; y++) {
            for (int x = 0; x < width; x++) {
                if ((pixels[y * width + x] >>> 24) >= 200) {
                    if (x < left) left = x;
                    if (x > right) right = x;
                    if (y < top) top = y;
                    if (y > bottom) bottom = y;
                }
            }
        }
        if (right < 0) return null;
        Rect box = new Rect(left, top, right + 1, bottom + 1);
        if (box.width() < width * 0.7f || box.height() < height * 0.7f) return null;
        if (Math.abs(box.width() - box.height()) > box.width() * 0.08f) return null;
        int dx = Math.round(box.width() * 0.12f);
        int dy = Math.round(box.height() * 0.12f);
        int[][] probes = {
                {box.centerX(), box.centerY()},
                {box.left + dx, box.centerY()},
                {box.right - 1 - dx, box.centerY()},
                {box.centerX(), box.top + dy},
                {box.centerX(), box.bottom - 1 - dy},
        };
        for (int[] probe : probes) {
            if ((pixels[probe[1] * width + probe[0]] >>> 24) < 200) return null;
        }
        return box;
    }
}
