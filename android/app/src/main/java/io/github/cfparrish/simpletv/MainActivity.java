package io.github.cfparrish.simpletv;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.database.ContentObserver;
import android.media.tv.TvContract;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;

import java.io.File;
import java.lang.ref.WeakReference;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Narrow, read-only Android TV adapter for Simple TV.
 *
 * It can enumerate launchable TV apps, read provider-published TV rows, decode
 * local artwork, and launch an exact provider-owned intent. For the catalog
 * shelves it also opens the system search for a title, the YouTube app for a
 * validated video id and the system settings, keeps one device secret
 * encrypted under an Android Keystore key, and reads and writes a few plain
 * files in the app's private storage. It deliberately has no package
 * deletion, settings mutation, overlay, notification, boot, or Watch Next
 * write path; the app's one accessibility service, the optional Home button,
 * is HomeButtonService.
 *
 * This class owns the Flutter channels, the threading and the lifecycle; each
 * job lives in its own class ({@link TvProviderReader}, {@link LaunchableApps},
 * {@link ArtworkReader}, {@link SystemLaunches}, {@link SecureStore},
 * {@link PrivateFiles}, {@link Diagnostics}), and where it lands when it is
 * back in front is decided by {@link Landing}.
 */
public final class MainActivity extends FlutterActivity {
    private static final String CHANNEL = "io.github.cfparrish.simpletv/platform";
    private static final String CONTENT_EVENTS = "io.github.cfparrish.simpletv/content_changes";
    private static final String HOME_INTENTS = "io.github.cfparrish.simpletv/home_intents";
    private static final int TV_LISTINGS_PERMISSION_REQUEST = 2207;

    // The launcher alive in this process. Android keeps a Home task and an
    // ordinary one apart even for a singleTask activity, so Simple TV
    // started as an app (Google TV's apps row, a plain start) and then as
    // Home (the Home button) is two activities, each with its own Flutter
    // engine and its own copy of the stored state, and the one behind would
    // save its old copy over the newer one in front.
    private static WeakReference<MainActivity> live = new WeakReference<>(null);

    private final ExecutorService io = Executors.newFixedThreadPool(3);
    // The apps' icons are drawn one at a time on a thread of their own, so a
    // row of them never holds up the provider reads at start.
    private final ExecutorService icons = Executors.newSingleThreadExecutor();
    private final Handler main = new Handler(Looper.getMainLooper());
    private final TvProviderReader providers = new TvProviderReader(this);
    private final LaunchableApps launchableApps = new LaunchableApps(this);
    private final ArtworkReader artwork = new ArtworkReader(this);
    private final Landing landing = new Landing();
    private final SystemLaunches launches = new SystemLaunches(this, landing);
    private final SecureStore secureStore = new SecureStore(this);
    private final PrivateFiles privateFiles = new PrivateFiles(this);
    private final Diagnostics diagnostics = new Diagnostics(this, providers, launchableApps);
    private MethodChannel.Result pendingTvListingsPermissionResult;
    private ContentObserver contentObserver;
    private EventChannel.EventSink homeIntentSink;
    private boolean resumed;
    // The screen going off and the screensaver are only broadcast to
    // receivers registered at run time; either means the next time the
    // launcher is in front it opens on For You at the top.
    private final BroadcastReceiver darkReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            landing.wentDark();
        }
    };

    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        final var messenger = flutterEngine.getDartExecutor().getBinaryMessenger();
        new MethodChannel(
                messenger,
                CHANNEL
        ).setMethodCallHandler(this::handleCall);
        new EventChannel(messenger, CONTENT_EVENTS).setStreamHandler(
                new EventChannel.StreamHandler() {
                    @Override
                    public void onListen(Object arguments, EventChannel.EventSink events) {
                        startContentObservation(events);
                    }

                    @Override
                    public void onCancel(Object arguments) {
                        stopContentObservation();
                    }
                }
        );
        new EventChannel(messenger, HOME_INTENTS).setStreamHandler(
                new EventChannel.StreamHandler() {
                    @Override
                    public void onListen(Object arguments, EventChannel.EventSink events) {
                        homeIntentSink = events;
                    }

                    @Override
                    public void onCancel(Object arguments) {
                        homeIntentSink = null;
                    }
                }
        );
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        // The new one is the one in front: the other one closes, and its
        // engine with it, so only one copy of the stored state is in use.
        MainActivity other = live.get();
        if (other != null && other != this && !other.isFinishing()) {
            other.finish();
        }
        live = new WeakReference<>(this);
        super.onCreate(savedInstanceState);
        IntentFilter filter = new IntentFilter(Intent.ACTION_SCREEN_OFF);
        filter.addAction(Intent.ACTION_DREAMING_STARTED);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // System broadcasts still reach a receiver no other app may use.
            registerReceiver(darkReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(darkReceiver, filter);
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        resumed = true;
        // Back from something the launcher opened: where the viewer was.
        // Opened from outside, or after the screen went off: For You at the
        // top, the same landing as Home pressed on the home screen.
        String landingEvent = landing.resumed();
        if (landingEvent != null && homeIntentSink != null) {
            homeIntentSink.success(landingEvent);
        }
    }

    @Override
    protected void onStop() {
        landing.stopped();
        super.onStop();
    }

    @Override
    protected void onPause() {
        resumed = false;
        super.onPause();
    }

    @Override
    public void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        if (!Intent.ACTION_MAIN.equals(intent.getAction())
                || !intent.hasCategory(Intent.CATEGORY_HOME)) {
            return;
        }
        // The check Android's own launcher uses: a HOME intent that arrives
        // while this activity is resumed and focused, and was not merely
        // brought to the front, is the Home button pressed on the home screen
        // itself. Dart then goes to For You at the top. A HOME intent that
        // returns the launcher from another app is not reported, and Dart
        // keeps the destination, row and card the viewer left.
        boolean alreadyOnHome = resumed
                && hasWindowFocus()
                && (intent.getFlags() & Intent.FLAG_ACTIVITY_BROUGHT_TO_FRONT)
                        != Intent.FLAG_ACTIVITY_BROUGHT_TO_FRONT;
        if (alreadyOnHome && homeIntentSink != null) {
            homeIntentSink.success("alreadyHome");
        }
    }

    @Override
    protected void onDestroy() {
        if (live.get() == this) live = new WeakReference<>(null);
        try {
            unregisterReceiver(darkReceiver);
        } catch (IllegalArgumentException notRegistered) {
            // onCreate did not get as far as registering it.
        }
        stopContentObservation();
        homeIntentSink = null;
        io.shutdownNow();
        icons.shutdownNow();
        super.onDestroy();
    }

    private void startContentObservation(EventChannel.EventSink events) {
        stopContentObservation();
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        contentObserver = new ContentObserver(main) {
            @Override
            public void onChange(boolean selfChange, Uri uri) {
                events.success("providerContentChanged");
            }
        };
        try {
            getContentResolver().registerContentObserver(
                    TvContract.WatchNextPrograms.CONTENT_URI,
                    true,
                    contentObserver
            );
            getContentResolver().registerContentObserver(
                    TvContract.Channels.CONTENT_URI,
                    true,
                    contentObserver
            );
            getContentResolver().registerContentObserver(
                    TvContract.PreviewPrograms.CONTENT_URI,
                    true,
                    contentObserver
            );
        } catch (SecurityException denied) {
            // Permission can still be granted by the viewer after Flutter starts.
            stopContentObservation();
        }
    }

    private void stopContentObservation() {
        if (contentObserver == null) return;
        try {
            getContentResolver().unregisterContentObserver(contentObserver);
        } catch (IllegalStateException ignored) {
            // The engine may already be detached while Android tears down the activity.
        }
        contentObserver = null;
    }

    private void handleCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "requestTvListingsPermission" -> requestTvListingsPermission(result);
            case "getLaunchableApps" -> runAsync(result, launchableApps::getLaunchableApps);
            case "getBackgroundsFolder" -> runAsync(result, () -> {
                // The app's own folder on the TV's storage: no
                // permission, gone with the app, filled over ADB.
                File folder = getExternalFilesDir("Backgrounds");
                return folder == null ? null : folder.getAbsolutePath();
            });
            case "getAppIcon" -> runAsync(
                    icons,
                    result,
                    () -> launchableApps.getAppIcon(call.argument("packageName"), intArgument(call, "size", 0))
            );
            case "getWatchNextPrograms" -> runAsync(
                    result,
                    // Watch Next is a shared, user-approved row. Do not silently
                    // discard entries merely because an app is absent from the
                    // designed Apps grid.
                    () -> providers.getWatchNextPrograms(Collections.emptySet(), true)
            );
            case "getDeviceWatchNextPrograms" -> runAsync(
                    result,
                    () -> providers.getWatchNextPrograms(Collections.emptySet(), true)
            );
            case "getPreviewChannels" -> runAsync(
                    result,
                    () -> providers.getPreviewChannels(
                            allowedPackages(call),
                            false,
                            stringSet(call, "titlePhrases")
                    )
            );
            case "readArtwork" -> runAsync(
                    result,
                    () -> artwork.readArtwork(call.argument("uri"))
            );
            case "getDiagnostics" -> runAsync(result, diagnostics::getDiagnostics);
            // Activities start from the main thread, which is where Flutter
            // delivers method calls; a launch has nothing slow to move off it.
            case "launchPackage" -> runOnCaller(
                    result,
                    () -> launches.launchPackage(call.argument("packageName"))
            );
            case "launchProviderIntent" -> runOnCaller(
                    result,
                    () -> launches.launchProviderIntent(
                            call.argument("intentUri"),
                            call.argument("expectedPackage")
                    )
            );
            case "openSystemSearch" -> runOnCaller(
                    result,
                    () -> launches.openSystemSearch(call.argument("query"))
            );
            case "playYouTubeTrailer" -> runOnCaller(
                    result,
                    () -> launches.playYouTubeTrailer(call.argument("videoId"))
            );
            case "searchYouTubeTrailer" -> runOnCaller(
                    result,
                    () -> launches.searchYouTubeTrailer(call.argument("title"))
            );
            case "openSystemSettings" -> runOnCaller(result, launches::openSystemSettings);
            case "openQuickSettings" -> runOnCaller(result, launches::openQuickSettings);
            case "getAppVersion" -> runOnCaller(result, launches::getAppVersion);
            // Keystore and file work is slow enough to leave the main thread.
            case "secureWrite" -> runAsync(result, () -> {
                secureStore.write(call.argument("key"), call.argument("value"));
                return null;
            });
            case "secureRead" -> runAsync(result, () -> secureStore.read(call.argument("key")));
            case "secureDelete" -> runAsync(result, () -> {
                secureStore.delete(call.argument("key"));
                return null;
            });
            case "privateFileWrite" -> runAsync(result, () -> {
                privateFiles.write(call.argument("name"), call.argument("contents"));
                return null;
            });
            case "privateFileRead" -> runAsync(
                    result,
                    () -> privateFiles.read(call.argument("name"))
            );
            case "privateFileDelete" -> runAsync(result, () -> {
                privateFiles.delete(call.argument("name"));
                return null;
            });
            default -> result.notImplemented();
        }
    }

    private void runOnCaller(MethodChannel.Result result, Work work) {
        try {
            result.success(work.run());
        } catch (Throwable error) {
            result.error("LAUNCH_FAILED", error.getClass().getSimpleName(), null);
        }
    }

    private void requestTvListingsPermission(MethodChannel.Result result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                checkSelfPermission("android.permission.READ_TV_LISTINGS") ==
                        PackageManager.PERMISSION_GRANTED) {
            result.success(true);
            return;
        }
        if (pendingTvListingsPermissionResult != null) {
            result.error(
                    "REQUEST_IN_PROGRESS",
                    "The TV listings permission request is already open.",
                    null
            );
            return;
        }
        pendingTvListingsPermissionResult = result;
        requestPermissions(
                new String[]{"android.permission.READ_TV_LISTINGS"},
                TV_LISTINGS_PERMISSION_REQUEST
        );
    }

    @Override
    public void onRequestPermissionsResult(
            int requestCode,
            String[] permissions,
            int[] grantResults
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode != TV_LISTINGS_PERMISSION_REQUEST) return;
        MethodChannel.Result result = pendingTvListingsPermissionResult;
        pendingTvListingsPermissionResult = null;
        if (result == null) return;
        result.success(
                grantResults.length > 0 &&
                        grantResults[0] == PackageManager.PERMISSION_GRANTED
        );
    }

    private void runAsync(MethodChannel.Result result, Work work) {
        runAsync(io, result, work);
    }

    private void runAsync(ExecutorService executor, MethodChannel.Result result, Work work) {
        executor.execute(() -> {
            try {
                Object value = work.run();
                main.post(() -> result.success(value));
            } catch (SecurityException denied) {
                main.post(() -> result.error(
                        "ACCESS_DENIED",
                        "Android denied read-only TV provider access.",
                        null
                ));
            } catch (Throwable error) {
                // Errors (an OutOfMemoryError while decoding artwork, say) must
                // answer the call too, or the Dart side waits for it forever.
                main.post(() -> result.error(
                        "PLATFORM_READ_FAILED",
                        error.getClass().getSimpleName(),
                        null
                ));
            }
        });
    }

    private Set<String> allowedPackages(MethodCall call) {
        return stringSet(call, "packages");
    }

    private int intArgument(MethodCall call, String argument, int fallback) {
        Object value = call.argument(argument);
        return value instanceof Number number ? number.intValue() : fallback;
    }

    private Set<String> stringSet(MethodCall call, String argument) {
        List<?> values = call.argument(argument);
        if (values == null) return Collections.emptySet();
        Set<String> result = new HashSet<>();
        for (Object value : values) {
            if (value instanceof String packageName && !packageName.isBlank()) {
                result.add(packageName);
            }
        }
        return result;
    }
}
