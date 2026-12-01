package io.github.cfparrish.simpletv;

/**
 * Where the launcher lands when it comes back to the front.
 *
 * After something the launcher itself started (an app from a card or a
 * tile, the system search, YouTube, the TV settings) the viewer comes back
 * to where they were. After anything else that took the launcher off the
 * screen (the viewer opening it from outside, the screen going off, the
 * television sleeping, the screensaver) it opens on For You at the top. A
 * pause that never hid the launcher (an overlay over it) changes nothing.
 *
 * Opening the launcher from outside while its task is in the background
 * brings the task to the front without a new intent, so it looks like a
 * plain resume; what tells the two apart is whether the launcher started
 * something since it was last in front. Leaving the launcher to an app it
 * opened, pressing Home there and opening the launcher again therefore
 * still returns to where the viewer was, as a Home press from that app
 * does.
 *
 * Plain Java with no Android types, so the rule can be read and checked on
 * its own; {@link MainActivity} feeds it the lifecycle and the broadcasts,
 * and {@link SystemLaunches} reports each start.
 *
 * It also tells {@link HomeButtonService}, which runs outside the activity,
 * when Google TV is in front because the viewer chose it in the launcher
 * (the Google TV tile, or Watch handing over to Google TV's title page):
 * then Google TV's home screen coming up is left alone. Any other
 * time it is replaced by the launcher.
 */
final class Landing {
    /** Sent to Dart when the launcher should open on For You at the top. */
    static final String OPENED = "opened";

    // Read by the Home button service; static because the service and the
    // activity are separate objects in one process.
    private static volatile boolean googleTvChosen;

    /** The viewer chose Google TV in the launcher, and has not come back. */
    static boolean googleTvChosen() {
        return googleTvChosen;
    }

    /** The screen went off: whatever the viewer was in has ended. */
    static void screenWentDark() {
        googleTvChosen = false;
    }

    /** Right before the launcher opens Google TV itself (its tile, Watch). */
    void willOpenGoogleTv() {
        googleTvChosen = true;
    }

    // The launcher started another activity since it was last in front.
    private boolean started;
    // The launcher left the screen (it was stopped) since it was last in front.
    private boolean hidden;
    // The screen went off or the screensaver began since then.
    private boolean wentDark;

    /** Right before the launcher starts another activity. */
    void willStart() {
        started = true;
    }

    /** A start that did not happen after all. */
    void startFailed() {
        started = false;
        googleTvChosen = false;
    }

    /** The launcher is no longer visible. */
    void stopped() {
        hidden = true;
    }

    /** The screen went off or the screensaver started. */
    void wentDark() {
        wentDark = true;
        started = false;
        googleTvChosen = false;
    }

    /**
     * The launcher is in front again: {@link #OPENED} when it should land on
     * For You at the top, null when it stays where it was. The record starts
     * again either way.
     */
    String resumed() {
        boolean opened = wentDark || (hidden && !started);
        started = false;
        googleTvChosen = false;
        hidden = false;
        wentDark = false;
        return opened ? OPENED : null;
    }
}
