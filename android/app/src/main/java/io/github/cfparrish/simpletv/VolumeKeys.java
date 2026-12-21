/* Simple TV - GPL-3.0-or-later */

package io.github.cfparrish.simpletv;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * Offers Android the keyboard layout that renames a remote's volume buttons
 * for Simple TV's volume bar ({@link VolumeBar}). Android reads the layout
 * from this receiver's meta-data (res/xml/volume_keyboard_layouts.xml) and
 * never calls it.
 */
public final class VolumeKeys extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        // Nothing to do: the layout is read from the meta-data.
    }
}
