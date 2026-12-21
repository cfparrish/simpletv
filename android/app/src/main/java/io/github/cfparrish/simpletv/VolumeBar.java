/* Simple TV - GPL-3.0-or-later */

package io.github.cfparrish.simpletv;

import android.accessibilityservice.AccessibilityService;
import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.media.AudioManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.view.animation.DecelerateInterpolator;

/**
 * Simple TV's own volume bar, on the right edge of the screen, for a TV
 * whose own bar sits where subtitles are.
 *
 * Some TVs take the remote's volume buttons before any app or
 * accessibility service sees them. A keyboard layout Simple TV offers
 * ({@link VolumeKeys}, res/raw/volume_keys.kcm) renames those buttons to F10,
 * F11 and F12 once it is assigned to the remote over ADB (SETUP.md), so they
 * reach the Home button service ({@link HomeButtonService}) instead. Simple
 * TV then changes the volume itself, without asking the system for its bar,
 * and shows this one. Removing the layout gives the buttons back to the TV.
 * Without the layout these keys never arrive and nothing here runs.
 */
final class VolumeBar {
    /** How long the bar stays after the last press. */
    private static final long SHOWN_MS = 2_000;

    /**
     * A held button steps on its own, as the TV's does: Android makes the
     * repeats for the app in front only after accessibility services have
     * seen the press, so the service gets the press and the release alone.
     */
    private static final long REPEAT_AFTER_MS = 400;
    private static final long REPEAT_EVERY_MS = 90;

    /** A release that never comes (a remote out of range) ends a hold here. */
    private static final long LONGEST_HOLD_MS = 15_000;

    private final AccessibilityService service;
    private final AudioManager audio;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Runnable hide = this::hide;
    private BarView view;

    /** The direction a held button steps in, and when the hold began. */
    private int heldDirection;
    private long heldSince;
    private final Runnable repeat = new Runnable() {
        @Override
        public void run() {
            if (heldDirection == 0) return;
            if (android.os.SystemClock.uptimeMillis() - heldSince > LONGEST_HOLD_MS) {
                heldDirection = 0;
                return;
            }
            adjust(heldDirection);
            main.postDelayed(this, REPEAT_EVERY_MS);
        }
    };

    VolumeBar(AccessibilityService service) {
        this.service = service;
        this.audio = service.getSystemService(AudioManager.class);
    }

    /** The keys the layout gives the remote's Mute, Volume down and Volume up. */
    static boolean isRenamedVolumeKey(int keyCode) {
        return keyCode == KeyEvent.KEYCODE_F10
                || keyCode == KeyEvent.KEYCODE_F11
                || keyCode == KeyEvent.KEYCODE_F12;
    }

    /**
     * One of the renamed keys: true when it is Simple TV's to act on. A
     * real keyboard's F10 to F12 stay with the app in front.
     */
    boolean onKey(KeyEvent event) {
        InputDevice device = event.getDevice();
        if (device != null && device.getKeyboardType() == InputDevice.KEYBOARD_TYPE_ALPHABETIC) {
            return false;
        }
        if (audio == null) return false;
        if (event.getAction() == KeyEvent.ACTION_UP) {
            stopHold();
            return true;
        }
        if (event.getAction() != KeyEvent.ACTION_DOWN || event.getRepeatCount() > 0) {
            return true;
        }
        stopHold();
        switch (event.getKeyCode()) {
            case KeyEvent.KEYCODE_F12 -> startHold(AudioManager.ADJUST_RAISE);
            case KeyEvent.KEYCODE_F11 -> startHold(AudioManager.ADJUST_LOWER);
            default -> adjust(AudioManager.ADJUST_TOGGLE_MUTE);
        }
        return true;
    }

    /** One step now, then more while the button stays down. */
    private void startHold(int direction) {
        adjust(direction);
        heldDirection = direction;
        heldSince = android.os.SystemClock.uptimeMillis();
        main.postDelayed(repeat, REPEAT_AFTER_MS);
    }

    void stopHold() {
        heldDirection = 0;
        main.removeCallbacks(repeat);
    }

    void dispose() {
        stopHold();
        main.removeCallbacks(hide);
        if (view == null) return;
        try {
            service.getSystemService(WindowManager.class).removeView(view);
        } catch (RuntimeException alreadyGone) {
            // The window went with the service.
        }
        view = null;
    }

    private void adjust(int direction) {
        try {
            // No FLAG_SHOW_UI: the system draws no bar for this change.
            audio.adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, 0);
        } catch (SecurityException refused) {
            // Do Not Disturb can refuse a mute; the bar still shows the level.
        }
        show();
    }

    private void show() {
        if (view == null) attach();
        if (view == null) return;
        boolean muted = Build.VERSION.SDK_INT >= Build.VERSION_CODES.M
                && audio.isStreamMute(AudioManager.STREAM_MUSIC);
        view.set(
                audio.getStreamVolume(AudioManager.STREAM_MUSIC),
                audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC),
                muted);
        view.appear();
        main.removeCallbacks(hide);
        main.postDelayed(hide, SHOWN_MS);
    }

    private void hide() {
        if (view != null) view.disappear();
    }

    private void attach() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP_MR1) return;
        int screenHeight = service.getResources().getDisplayMetrics().heightPixels;
        // Laid out on a 1080-line screen and scaled: 74 by 240 pixels, 40
        // from the right edge, its middle at 40 percent of the height, clear
        // of subtitles at the top and the bottom.
        float scale = screenHeight / 1080f;
        int width = Math.round(74 * scale);
        int height = Math.round(240 * scale);
        WindowManager.LayoutParams params = new WindowManager.LayoutParams(
                width,
                height,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.END;
        params.x = Math.round(40 * scale);
        params.y = Math.round(screenHeight * 0.40f - height / 2f);
        BarView created = new BarView(service);
        created.setAlpha(0f);
        try {
            service.getSystemService(WindowManager.class).addView(created, params);
            view = created;
        } catch (RuntimeException refused) {
            view = null;
        }
    }

    /**
     * The bar: a tall dark glass capsule with the TV's number for the level
     * at the top, the level as a glowing column that rises from the bottom,
     * and a speaker underneath (struck through when muted).
     */
    static final class BarView extends View {
        private static final int GLASS_TOP = 0xF01B212B;
        private static final int GLASS_BOTTOM = 0xF00C0F14;
        private static final int HAIRLINE = 0x24FFFFFF;
        private static final int INK = 0xFFF7F7F4;
        private static final int FAINT = 0x75FFFFFF;
        private static final int TRACK = 0x26FFFFFF;
        private static final int ACCENT_LOW = 0xFF7FB6E6;
        private static final int ACCENT_HIGH = 0xFFD8ECFB;
        private static final int GLOW = 0x997FB6E6;
        /** Where the level's track runs, on the 400-unit-tall bar. */
        private static final float TRACK_TOP = 112;
        private static final float TRACK_BOTTOM = 320;

        private final Paint glass = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();
        private final Path speaker = new Path();
        private ValueAnimator levelAnimator;
        private float shown;
        private int level;
        private int max = 1;
        private boolean muted;
        private boolean visible;

        BarView(Context context) {
            super(context);
            text.setTextAlign(Paint.Align.CENTER);
            text.setTypeface(typeface(context));
            line.setStyle(Paint.Style.STROKE);
            line.setColor(HAIRLINE);
        }

        /** Figtree, the launcher's typeface, at its extra-bold weight. */
        private static Typeface typeface(Context context) {
            String path = "flutter_assets/assets/fonts/Figtree-VariableFont_wght.ttf";
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Typeface heavy = new Typeface.Builder(context.getAssets(), path)
                            .setFontVariationSettings("'wght' 800")
                            .build();
                    if (heavy != null) return heavy;
                }
                return Typeface.create(
                        Typeface.createFromAsset(context.getAssets(), path), Typeface.BOLD);
            } catch (RuntimeException missing) {
                return Typeface.DEFAULT_BOLD;
            }
        }

        void set(int level, int max, boolean muted) {
            this.level = Math.max(0, level);
            this.max = Math.max(1, max);
            this.muted = muted;
            float target = muted ? 0f : (float) this.level / this.max;
            if (levelAnimator != null) levelAnimator.cancel();
            if (!visible) {
                shown = target;
                invalidate();
                return;
            }
            levelAnimator = ValueAnimator.ofFloat(shown, target);
            levelAnimator.setDuration(90);
            levelAnimator.setInterpolator(new DecelerateInterpolator());
            levelAnimator.addUpdateListener(animation -> {
                shown = (float) animation.getAnimatedValue();
                invalidate();
            });
            levelAnimator.start();
        }

        @Override
        protected void onSizeChanged(int width, int height, int oldWidth, int oldHeight) {
            super.onSizeChanged(width, height, oldWidth, oldHeight);
            float unit = height / 400f;
            glass.setShader(new LinearGradient(0, 0, 0, height, GLASS_TOP, GLASS_BOTTOM,
                    Shader.TileMode.CLAMP));
            fill.setShader(new LinearGradient(0, TRACK_BOTTOM * unit, 0, TRACK_TOP * unit,
                    ACCENT_LOW, ACCENT_HIGH, Shader.TileMode.CLAMP));
            fill.setShadowLayer(12 * unit, 0, 0, GLOW);
        }

        void appear() {
            if (visible) return;
            visible = true;
            animate().cancel();
            // Quick, so the bar answers the press as the TV's own does.
            setTranslationX(getWidth() * 0.15f);
            animate().alpha(1f).translationX(0f).setDuration(80)
                    .setInterpolator(new DecelerateInterpolator()).start();
        }

        void disappear() {
            visible = false;
            animate().cancel();
            animate().alpha(0f).translationX(getWidth() * 0.3f).setDuration(240).start();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float width = getWidth();
            float height = getHeight();
            float unit = height / 400f;
            float middle = width / 2f;

            // The capsule, a little lighter at the top, with a hairline edge.
            rect.set(0, 0, width, height);
            canvas.drawRoundRect(rect, width / 2f, width / 2f, glass);
            line.setStrokeWidth(Math.max(1f, unit * 1.5f));
            rect.inset(unit, unit);
            canvas.drawRoundRect(rect, width / 2f, width / 2f, line);

            // The TV's number for the level, or Off.
            text.setColor(muted ? FAINT : INK);
            text.setTextSize((muted ? 32 : 50) * unit);
            canvas.drawText(muted ? "Off" : Integer.toString(level), middle, 82 * unit, text);

            // The level: a track and a column that rises from its foot.
            float trackWidth = 14 * unit;
            float trackTop = TRACK_TOP * unit;
            float trackBottom = TRACK_BOTTOM * unit;
            paint.setStyle(Paint.Style.FILL);
            paint.setColor(TRACK);
            rect.set(middle - trackWidth / 2, trackTop, middle + trackWidth / 2, trackBottom);
            canvas.drawRoundRect(rect, trackWidth / 2, trackWidth / 2, paint);
            if (shown > 0f) {
                float top = trackBottom - (trackBottom - trackTop) * Math.min(1f, shown);
                rect.set(middle - trackWidth / 2, Math.min(top, trackBottom - trackWidth),
                        middle + trackWidth / 2, trackBottom);
                canvas.drawRoundRect(rect, trackWidth / 2, trackWidth / 2, fill);
            }

            drawSpeaker(canvas, middle, 356 * unit, unit);
        }

        /** A speaker, with sound waves, or struck through when muted. */
        private void drawSpeaker(Canvas canvas, float centre, float middle, float unit) {
            float left = centre - 16 * unit;
            speaker.reset();
            speaker.moveTo(left, middle - 6 * unit);
            speaker.lineTo(left + 7 * unit, middle - 6 * unit);
            speaker.lineTo(left + 16 * unit, middle - 14 * unit);
            speaker.lineTo(left + 16 * unit, middle + 14 * unit);
            speaker.lineTo(left + 7 * unit, middle + 6 * unit);
            speaker.lineTo(left, middle + 6 * unit);
            speaker.close();
            paint.setStyle(Paint.Style.FILL);
            paint.setColor(muted ? FAINT : INK);
            canvas.drawPath(speaker, paint);

            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeWidth(3 * unit);
            paint.setStrokeCap(Paint.Cap.ROUND);
            if (muted) {
                canvas.drawLine(left + 22 * unit, middle - 7 * unit,
                        left + 34 * unit, middle + 7 * unit, paint);
                canvas.drawLine(left + 34 * unit, middle - 7 * unit,
                        left + 22 * unit, middle + 7 * unit, paint);
                return;
            }
            rect.set(left + 12 * unit, middle - 8 * unit, left + 28 * unit, middle + 8 * unit);
            canvas.drawArc(rect, -50, 100, false, paint);
            if (level * 2 > max) {
                rect.set(left + 10 * unit, middle - 15 * unit, left + 38 * unit, middle + 15 * unit);
                canvas.drawArc(rect, -50, 100, false, paint);
            }
        }
    }
}
