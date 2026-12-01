package io.github.cfparrish.simpletv;

import android.app.Activity;
import android.app.SearchManager;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.net.Uri;
import android.provider.Settings;

import java.util.regex.Pattern;

/**
 * Everything the launcher starts: an app by package, a provider's own
 * playback intent, the system search for a title, the YouTube app for a
 * validated video id and the system settings. Launches are built here from
 * validated input; the server never supplies an intent or a URL, and Dart
 * validates the same inputs before calling.
 */
final class SystemLaunches {
    private static final int MAX_SEARCH_QUERY_CHARS = 200;
    private static final String YOUTUBE_TV_PACKAGE = "com.google.android.youtube.tv";
    static final String GOOGLE_TV_HOME_PACKAGE = "com.google.android.apps.tv.launcherx";
    private static final String OPEN_NOTIFICATION_HANDLER_PANEL =
            "android.app.action.OPEN_NOTIFICATION_HANDLER_PANEL";
    private static final Pattern YOUTUBE_VIDEO_ID = Pattern.compile("[A-Za-z0-9_-]{11}");
    private static final int URI_GRANT_FLAGS = Intent.FLAG_GRANT_READ_URI_PERMISSION
            | Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            | Intent.FLAG_GRANT_PREFIX_URI_PERMISSION;

    // Launches start from the activity so that the ones started without
    // FLAG_ACTIVITY_NEW_TASK stack on the launcher's own task.
    private final Activity activity;
    // Told about every start, so that coming back from it keeps the place.
    private final Landing landing;

    SystemLaunches(Activity activity, Landing landing) {
        this.activity = activity;
        this.landing = landing;
    }

    /**
     * Google TV's own home screen. It has no Leanback launch activity, but it
     * exports its Home activity, so it opens like an app: the way back to it
     * once this launcher is the TV's Home app.
     */
    static Intent googleTvHome() {
        return new Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_HOME)
                .setPackage(GOOGLE_TV_HOME_PACKAGE);
    }

    boolean launchPackage(String packageName) {
        if (packageName == null || packageName.isBlank()) return false;
        if (GOOGLE_TV_HOME_PACKAGE.equals(packageName)) {
            landing.willOpenGoogleTv();
            return startResolved(googleTvHome().addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        }
        PackageManager manager = activity.getPackageManager();
        Intent intent = manager.getLeanbackLaunchIntentForPackage(packageName);
        if (intent == null) intent = manager.getLaunchIntentForPackage(packageName);
        if (intent == null) return false;
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        start(intent);
        return true;
    }

    boolean launchProviderIntent(String rawIntent, String expectedPackage) throws Exception {
        if (rawIntent == null || rawIntent.isBlank()
                || expectedPackage == null || expectedPackage.isBlank()) return false;
        Intent intent = Intent.parseUri(rawIntent, Intent.URI_INTENT_SCHEME);
        // A provider-written URI can carry URI permission grants. Those would
        // be granted with this launcher's own access; the target app gets
        // only its intent.
        intent.setFlags(intent.getFlags() & ~URI_GRANT_FLAGS);
        ResolveInfo resolved = activity.getPackageManager().resolveActivity(
                intent,
                PackageManager.MATCH_DEFAULT_ONLY
        );
        if (resolved == null || resolved.activityInfo == null) return false;
        if (!expectedPackage.equals(resolved.activityInfo.packageName)) return false;
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        start(intent);
        return true;
    }

    boolean openSystemSearch(String rawQuery) {
        if (rawQuery == null) return false;
        String query = rawQuery.trim();
        if (query.isEmpty() || query.length() > MAX_SEARCH_QUERY_CHARS) return false;
        // No FLAG_ACTIVITY_NEW_TASK here: launched into its own task, the TV's
        // search finished to the system home on Back (seen on Android 14).
        // Started from this activity it stacks on this task, so
        // Back from the search returns to the panel.
        Intent intent = new Intent(SearchManager.INTENT_ACTION_GLOBAL_SEARCH)
                .putExtra(SearchManager.QUERY, query);
        // The search hands over to Google TV's title page.
        landing.willOpenGoogleTv();
        return startResolved(intent);
    }

    boolean playYouTubeTrailer(String videoId) {
        if (videoId == null || !YOUTUBE_VIDEO_ID.matcher(videoId).matches()) return false;
        Uri uri = new Uri.Builder()
                .scheme("https")
                .authority("www.youtube.com")
                .path("watch")
                .appendQueryParameter("v", videoId)
                .build();
        return openInYouTube(uri);
    }

    /**
     * The fallback for a title with no usable video id: the YouTube app on a
     * search for "<title> trailer", which lands on the results page with the
     * official trailer first. The title is the only input and it is cleaned
     * here (control characters out, length capped) before it becomes a query
     * parameter; nothing from the server is ever used as a URL.
     */
    boolean searchYouTubeTrailer(String rawTitle) {
        if (rawTitle == null) return false;
        StringBuilder cleaned = new StringBuilder();
        for (int index = 0; index < rawTitle.length(); index++) {
            char character = rawTitle.charAt(index);
            cleaned.append(Character.isISOControl(character) ? ' ' : character);
        }
        String title = cleaned.toString().trim().replaceAll("\\s+", " ");
        if (title.isEmpty()) return false;
        if (title.length() > MAX_SEARCH_QUERY_CHARS) {
            title = title.substring(0, MAX_SEARCH_QUERY_CHARS).trim();
        }
        Uri uri = new Uri.Builder()
                .scheme("https")
                .authority("www.youtube.com")
                .path("results")
                .appendQueryParameter("search_query", title + " trailer")
                .build();
        return openInYouTube(uri);
    }

    private boolean openInYouTube(Uri uri) {
        Intent intent = new Intent(Intent.ACTION_VIEW, uri)
                .setPackage(YOUTUBE_TV_PACKAGE)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (intent.resolveActivity(activity.getPackageManager()) == null) {
            // Without the TV app, whatever handles YouTube links may open it.
            intent.setPackage(null);
        }
        return startResolved(intent);
    }

    boolean openSystemSettings() {
        return startResolved(
                new Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        );
    }

    /**
     * Google TV's quick settings panel (input, picture, sound, Wi-Fi, sleep
     * timer), the one its home screen's gear opens, else the TV's settings.
     * The panel is the home app's "notification handler panel", which
     * Android lets only the system start (a direct start was refused for
     * want of STATUS_BAR_SERVICE on the TV it was tested on). The direct start
     * is still tried first, for a TV that allows it; then the system is
     * asked to open its panel, which on Google TV is that same one.
     */
    boolean openQuickSettings() {
        Intent panel = new Intent(OPEN_NOTIFICATION_HANDLER_PANEL)
                .setPackage(GOOGLE_TV_HOME_PACKAGE)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (panel.resolveActivity(activity.getPackageManager()) != null) {
            try {
                start(panel);
                return true;
            } catch (SecurityException refused) {
                // Only the system may start it here: ask the system.
            }
            if (expandSystemPanel()) return true;
        }
        return openSystemSettings();
    }

    /**
     * The system's own panel, as a status bar pull opens it on a phone.
     * StatusBarManager.expandNotificationsPanel is hidden from the SDK
     * (guarded by the ordinary EXPAND_STATUS_BAR permission), so it is
     * reached by reflection, and any failure only falls through to the
     * settings.
     */
    private boolean expandSystemPanel() {
        Object statusBar = activity.getSystemService("statusbar");
        if (statusBar == null) return false;
        landing.willStart();
        try {
            statusBar.getClass().getMethod("expandNotificationsPanel").invoke(statusBar);
            return true;
        } catch (ReflectiveOperationException | RuntimeException failed) {
            landing.startFailed();
            return false;
        }
    }

    String getAppVersion() {
        try {
            PackageInfo info = activity.getPackageManager()
                    .getPackageInfo(activity.getPackageName(), 0);
            return info.versionName;
        } catch (PackageManager.NameNotFoundException missing) {
            return null;
        }
    }

    private boolean startResolved(Intent intent) {
        if (intent.resolveActivity(activity.getPackageManager()) == null) return false;
        start(intent);
        return true;
    }

    /** Every start goes through here, so the launcher knows it left on its own. */
    private void start(Intent intent) {
        landing.willStart();
        try {
            activity.startActivity(intent);
        } catch (RuntimeException failed) {
            landing.startFailed();
            throw failed;
        }
    }
}
