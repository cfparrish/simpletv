package io.github.cfparrish.simpletv;

import android.accessibilityservice.AccessibilityService;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityEvent;

/**
 * The Home button on a TV whose own launcher keeps it.
 *
 * Google TV's launcher declares its home screen at an intent priority no
 * other app may use, so choosing Simple TV as the Home app changes nothing
 * there. This accessibility service is off until the viewer turns
 * it on in the TV's accessibility settings, and off again there at any
 * time. It does two things and nothing else:
 *
 * - It takes the Home button. A press opens Simple TV with the same intent
 *   Android's Home sends, so {@link MainActivity} still tells Home on the
 *   home screen (For You at the top) from Home in an app (back where the
 *   viewer was). Holding Home opens the TV's quick settings panel, which is
 *   what holding it does on Google TV.
 * - When Google TV's home screen comes up (the TV turning on with its
 *   power-on choice set to the home screen, an app closing back to it, a
 *   Home press the key filter did not see), it opens Simple TV in its
 *   place. It leaves Google TV alone only when the viewer chose it in Simple
 *   TV (the Google TV tile, or Watch handing over to Google TV's title
 *   page), which is what {@link Landing#googleTvChosen()} records.
 * - When Simple TV's volume bar is set up, it turns the remote's renamed
 *   volume buttons into volume changes and shows that bar
 *   ({@link VolumeBar}).
 *
 * Its configuration (res/xml/home_button_service.xml) limits it to key
 * filtering and to window changes from Google TV's launcher alone; it never
 * reads what is on the screen. Of the keys, it acts on Home and on the
 * remote's renamed volume buttons (only there when the volume bar is set
 * up).
 */
public final class HomeButtonService extends AccessibilityService {
    private static final String GOOGLE_TV_HOME_ACTIVITY =
            SystemLaunches.GOOGLE_TV_HOME_PACKAGE + ".home.HomeActivity";

    /** How long Home must be held before it counts as held, not pressed. */
    private static final long HOLD_MS = 600;

    private final Handler main = new Handler(Looper.getMainLooper());
    private final SwapGuard guard = new SwapGuard();
    private VolumeBar volume;
    private boolean homeHeld;

    private final Runnable holdHome = () -> {
        homeHeld = true;
        performGlobalAction(GLOBAL_ACTION_NOTIFICATIONS);
    };

    // The screen going off ends whatever the viewer was doing: the next
    // Google TV home screen (the TV turning on) is replaced again.
    private final BroadcastReceiver darkReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            Landing.screenWentDark();
            guard.reset();
        }
    };

    @Override
    protected void onServiceConnected() {
        super.onServiceConnected();
        volume = new VolumeBar(this);
        IntentFilter filter = new IntentFilter(Intent.ACTION_SCREEN_OFF);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(darkReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(darkReceiver, filter);
        }
    }

    @Override
    public void onDestroy() {
        main.removeCallbacks(holdHome);
        if (volume != null) volume.dispose();
        try {
            unregisterReceiver(darkReceiver);
        } catch (IllegalArgumentException notRegistered) {
            // The service was never connected.
        }
        super.onDestroy();
    }

    @Override
    protected boolean onKeyEvent(KeyEvent event) {
        if (VolumeBar.isRenamedVolumeKey(event.getKeyCode())) {
            return volume != null && volume.onKey(event);
        }
        if (event.getKeyCode() != KeyEvent.KEYCODE_HOME) return false;
        // Every Home event is kept from the system, or Google TV would open
        // as well. The press is acted on when the key comes up, so a hold
        // can be told from it, as Android's own Home does.
        if (event.getAction() == KeyEvent.ACTION_DOWN) {
            if (event.getRepeatCount() == 0) {
                homeHeld = false;
                main.removeCallbacks(holdHome);
                main.postDelayed(holdHome, HOLD_MS);
            }
        } else if (event.getAction() == KeyEvent.ACTION_UP) {
            main.removeCallbacks(holdHome);
            if (!homeHeld && !event.isCanceled()) openSimpleTv();
            homeHeld = false;
        }
        return true;
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        if (event == null || event.getEventType() != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            return;
        }
        if (!SystemLaunches.GOOGLE_TV_HOME_PACKAGE.equals(String.valueOf(event.getPackageName()))
                || !GOOGLE_TV_HOME_ACTIVITY.equals(String.valueOf(event.getClassName()))) {
            return;
        }
        if (Landing.googleTvChosen()) return;
        if (guard.allow(SystemClock.elapsedRealtime())) openSimpleTv();
    }

    @Override
    public void onInterrupt() {
        main.removeCallbacks(holdHome);
        if (volume != null) volume.stopHold();
        homeHeld = false;
    }

    /** Simple TV in front, as Android's Home would bring it. */
    private void openSimpleTv() {
        Intent home = new Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_HOME)
                .setClass(this, MainActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED);
        try {
            startActivity(home);
        } catch (RuntimeException refused) {
            // Nothing else to do: Google TV stays in front, as without the service.
        }
    }

    /**
     * Keeps a failing start from turning into a loop: if Google TV's home
     * screen keeps coming back, it is replaced at most {@link #MAX_SWAPS}
     * times in {@link #WINDOW_MS}, then left alone until the screen next goes
     * off. One appearance can report more than one window change, so changes
     * within {@link #SETTLE_MS} of a replacement count once.
     */
    static final class SwapGuard {
        static final int MAX_SWAPS = 3;
        static final long WINDOW_MS = 20_000;
        static final long SETTLE_MS = 1_500;

        private final long[] swaps = new long[MAX_SWAPS];
        private int count;
        private boolean stopped;

        boolean allow(long now) {
            if (stopped) return false;
            if (count > 0 && now - swaps[(count - 1) % MAX_SWAPS] < SETTLE_MS) return false;
            int recent = 0;
            for (int i = Math.max(0, count - MAX_SWAPS); i < count; i++) {
                if (now - swaps[i % MAX_SWAPS] < WINDOW_MS) recent++;
            }
            if (recent >= MAX_SWAPS) {
                stopped = true;
                return false;
            }
            swaps[count % MAX_SWAPS] = now;
            count++;
            return true;
        }

        void reset() {
            count = 0;
            stopped = false;
        }
    }
}
