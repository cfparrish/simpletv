# Setting up Simple TV

This puts Simple TV on a Google TV or Android TV from a computer on the same
home network. It takes about 15 minutes. Nothing in it changes the TV's own
software: Simple TV is an app like any other, and removing it puts everything
back.

## The easy way: an AI assistant does the typing

Use an assistant that can run commands on your computer, such as
[Claude Code](https://claude.com/claude-code) in a terminal, the Claude desktop
app or a code editor. (Claude in a web browser can't reach your TV.) Open it in
any folder and paste:

```text
Set up Simple TV on my TV by following
https://github.com/cfparrish/simpletv/blob/main/SETUP.md. Explain each step
before you run it, and ask me before installing anything on this computer.
```

You press buttons on the remote, read codes off the TV and answer yes or no.
The assistant runs the commands and checks each step.

## For the assistant

You are helping a person install Simple TV on their TV. Read this whole file
before you start, then lead them through steps 1 to 12 in order.

**ADB from this computer is the only way to install it.** Don't suggest the
Play Store (Simple TV isn't there), downloading the file on the TV (Downloader,
a browser, "Send files to TV") or a USB stick. On Android 13 and later, an app
installed from a file on the TV can be barred from the accessibility setting
that the Home button switch needs; an app installed over ADB is not. ADB is
also how the person's pictures get onto the TV. If ADB won't connect, help
them fix that rather than trying another way.

How to work with the person:

- Go one step at a time. For anything on the TV, say exactly what to press, in
  plain words ("on the remote, open Settings, then System, then About"), wait
  for them to say it's done, then check with a command before moving on.
- Explain each command in a sentence before running it.
- Ask before downloading or installing anything on the computer. Downloading
  ADB means accepting Google's terms for it: give them the page link (step 1)
  and wait for their OK.
- Before sending anything to the TV (installing, opening an app or a settings
  screen), ask whether someone is watching it.
- If `adb devices` lists more than one device, use `adb -s <serial>` in every
  command.
- If a step fails, say what failed in plain words and use that step's own
  fixes and "If something goes wrong" at the end.
- Change nothing else on the TV: no factory reset, no other app removed or
  disabled, no other setting changed.
- A screenshot of the TV helps when the person isn't sure what the screen
  shows: `adb exec-out screencap -p > tv.png`, then look at the file. It
  captures whatever is on the screen, so ask first, and delete it afterwards.
- In Windows PowerShell, double quotes inside `adb shell "..."` can be
  dropped, and plain `curl` is a different command (use `curl.exe`). The
  commands here need no quotes on the TV side; if you write one that does,
  put it in a script, `adb push` it to `/data/local/tmp/` and run it with
  `adb shell sh /data/local/tmp/<file>`.
- Finish with step 12, and confirm that `adb devices` no longer lists the TV.

What to know about Simple TV:

- Its app id is `io.github.cfparrish.simpletv`, and
  `adb shell am start -n io.github.cfparrish.simpletv/.MainActivity` opens it.
- `adb shell dumpsys activity activities | grep -m1 topResumedActivity` shows
  which app is in front.
- The person's own pictures go in
  `/sdcard/Android/data/io.github.cfparrish.simpletv/files/Backgrounds/`
  (step 8).
- **The Home button switch.** Google TV's own home screen (the app
  `com.google.android.apps.tv.launcherx`) claims the Home button at a priority
  no other app can have, so choosing Simple TV as the Home app in Android
  doesn't change what Home does on Google TV. Simple TV therefore includes a
  small accessibility service, "Simple TV Home button"
  (`io.github.cfparrish.simpletv/io.github.cfparrish.simpletv.HomeButtonService`),
  which stays off until it is turned on. When it is on:
  - a Home press opens Simple TV, and holding Home opens the TV's quick
    settings;
  - when Google TV's home screen comes up on its own (the TV turning on, an app
    closing), Simple TV opens in its place;
  - choosing Google TV inside Simple TV (its Google TV tile, or Watch on a
    title) leaves Google TV on the screen.

  It acts only on the Home key and on Google TV's home screen, can't read what
  is on the screen, and keeps nothing. Step 10 turns it on, by the person in
  the TV's settings or by you over ADB, and also makes Simple TV Android's
  Home app so the TV's own setting agrees.
- Key presses sent with `adb shell input keyevent` don't pass through
  accessibility services, so `input keyevent KEYCODE_HOME` always shows Google
  TV. To test the switch, ask the person to press Home on the real remote.

## What you need

- A TV or box running Google TV or Android TV. Samsung and LG TVs can't run it.
- A computer (Windows, macOS or Linux) on the same network as the TV. A TV on
  Ethernet works too, though some boxes refuse wireless debugging over
  Ethernet.
- The TV's remote.

## 1. Get ADB on the computer

ADB comes in Google's SDK Platform-Tools. Check first:

```sh
adb version
```

If it's missing, Google's download page is
https://developer.android.com/tools/releases/platform-tools (downloading means
accepting the terms shown there). The direct links:

- Windows: https://dl.google.com/android/repository/platform-tools-latest-windows.zip
- macOS: https://dl.google.com/android/repository/platform-tools-latest-darwin.zip
- Linux: https://dl.google.com/android/repository/platform-tools-latest-linux.zip

Unzip it into the folder you're working in. That makes a `platform-tools`
folder with `adb` inside: run it from there (`./platform-tools/adb` on macOS or
Linux, `.\platform-tools\adb.exe` in PowerShell), or add the folder to the
PATH for this session. If Windows asks whether adb may use the network, allow
it on private networks.

## 2. Turn on wireless debugging on the TV

On the TV: Settings, System, About. Select **Android TV OS build** (on some
TVs just **Build**) seven times, until the TV says you are now a developer.

Then Settings, System, **Developer options**, **Wireless debugging**: turn it
on, and choose **Pair device with pairing code**. The TV shows an address with
a port (for example `192.168.1.20:37105`) and a six-digit code. Keep that
screen open.

If the TV has no Wireless debugging (some older TVs), turn on **USB
debugging** (or **Network debugging**) instead, and in step 3 run only
`adb connect <TV address>:5555`, then accept the prompt on the TV.

## 3. Connect the computer to the TV

Pair, with the address, port and code from the pairing screen (the code
expires quickly):

```sh
adb pair 192.168.1.20:37105 123456
```

After pairing, adb often connects by itself, so check first:

```sh
adb devices
```

If the TV is listed as `device` (often under a long name ending in
`._adb-tls-connect._tcp`), go on to step 4. If not, connect with the address
and port on the main **Wireless debugging** screen (a different port from the
pairing one), and check again:

```sh
adb connect 192.168.1.20:41345
adb devices
```

If the TV asks whether to allow the computer, accept.

## 4. Download Simple TV and check it

Find out which build the TV needs:

```sh
adb shell getprop ro.product.cpu.abi
```

Download the matching file from the latest release, and its checksums:

- `armeabi-v7a` (most TVs):
  https://github.com/cfparrish/simpletv/releases/latest/download/SimpleTV-armeabi-v7a-release.apk
- `arm64-v8a`:
  https://github.com/cfparrish/simpletv/releases/latest/download/SimpleTV-arm64-v8a-release.apk
- anything else, or unsure:
  https://github.com/cfparrish/simpletv/releases/latest/download/SimpleTV-universal-release.apk
- checksums:
  https://github.com/cfparrish/simpletv/releases/latest/download/SHA256SUMS.txt

Check the file's SHA-256 against its line in `SHA256SUMS.txt` (the release
notes list them too):

```sh
# Windows (PowerShell)
Get-FileHash SimpleTV-armeabi-v7a-release.apk -Algorithm SHA256
# macOS and Linux
shasum -a 256 SimpleTV-armeabi-v7a-release.apk
```

If they differ, don't install it. Every release is signed with the same key.
If the computer has a JDK or the Android build tools, you can also check the
signer: `keytool -printcert -jarfile <file>` or
`apksigner verify --print-certs <file>` should show the certificate SHA-256
`01:BA:8A:C6:B7:4A:A0:D1:51:53:05:EF:D9:66:4A:45:59:88:7E:61:D5:BD:B8:07:DE:77:CC:51:6A:47:94:8D`.

## 5. Install

```sh
adb install SimpleTV-armeabi-v7a-release.apk
```

(Use the file you downloaded.) If it fails with
`INSTALL_FAILED_UPDATE_INCOMPATIBLE`, a copy signed with a different key is
already on the TV. Removing it (`adb uninstall io.github.cfparrish.simpletv`)
loses that copy's settings, so ask first.

## 6. Open Simple TV

On the TV, open Simple TV from the apps row, or from the computer:

```sh
adb shell am start -n io.github.cfparrish.simpletv/.MainActivity
```

The first time, the TV asks whether Simple TV may read TV listings. Choose
**Allow**: this fills Continue Watching and the rows your apps publish. If the
question was dismissed, run
`adb shell pm grant io.github.cfparrish.simpletv android.permission.READ_TV_LISTINGS`,
or allow it in the TV's Settings, Apps, Simple TV, Permissions.

## 7. Choose your apps

In Simple TV, press Up to reach the top bar, move to the sliders icon at the
top right, and press Select: that is Settings. (The gear beside it opens the
TV's own quick settings.) Under **Apps**, Select moves an app between "on
your home screen" and "also on this TV"; hold Select on an app on the left to
pick it up, move it with Up and Down, and Select to put it down. Every change
is kept at once.

## 8. Add your own pictures (optional)

The background goes through three paintings and any pictures you add.
Settings, **Background** shows the folder and how many pictures it holds. It
starts empty.

Pictures 1920 pixels wide or more look sharpest (the TV draws its screen at
1920 by 1080, so bigger files gain nothing), as JPEG, PNG or WebP files of up
to 30 MB each. They are shown in name order, so number the names if the order
matters. Crop them to 16:9 first if you can, keeping the subject in the upper
half: the rows cover the lower part of the screen. Then copy each one:

```sh
adb shell mkdir -p /sdcard/Android/data/io.github.cfparrish.simpletv/files/Backgrounds
adb push 01-mountains.jpg /sdcard/Android/data/io.github.cfparrish.simpletv/files/Backgrounds/
```

New pictures join the next time Simple TV opens. Settings, Background also
lets you mix in pictures from what you are watching.

## 9. Link Ruh (optional)

Ruh is invite-only for now; if you don't use it, skip this step. In Simple
TV: Settings, **Ruh account**, **Connect**. The TV shows an eight-character
code. On your phone, in Ruh: Me, the menu, **TV**, **Connect a TV**, and
enter it. Only enter a code that is on your own TV. If your Ruh app has no TV
option yet, linking isn't open to your account yet; everything else works
without it.

## 10. Make the Home button open Simple TV (recommended)

Google TV keeps the remote's Home button for its own home screen, whatever the
TV's settings say. The "Simple TV Home button" switch hands Home to Simple TV
(see "For the assistant" above for exactly what it does). Explain it, ask
whether to turn it on, then use either way.

**On the TV.** Open the accessibility settings (or, on the remote: Settings,
System, Accessibility):

```sh
adb shell am start -a android.settings.ACCESSIBILITY_SETTINGS
```

Select **Simple TV Home button**, turn it on, and accept Android's warning.
Android shows that warning for every app that uses this setting.

**Or over ADB.** Read the current list first, and keep whatever is in it:

```sh
adb shell settings get secure enabled_accessibility_services
```

If that printed `null` or nothing:

```sh
adb shell settings put secure enabled_accessibility_services io.github.cfparrish.simpletv/io.github.cfparrish.simpletv.HomeButtonService
```

Otherwise put back the old value with Simple TV's entry added after a colon:
`adb shell settings put secure enabled_accessibility_services <old value>:io.github.cfparrish.simpletv/io.github.cfparrish.simpletv.HomeButtonService`.
Then:

```sh
adb shell settings put secure accessibility_enabled 1
```

**Either way, also make Simple TV Android's Home app**, so the TV's own Home
setting agrees with the switch (on Google TV this alone doesn't move the Home
button). Note the current holder first, to give it back if this is ever
undone:

```sh
adb shell cmd role get-role-holders --user 0 android.app.role.HOME
adb shell cmd role add-role-holder --user 0 android.app.role.HOME io.github.cfparrish.simpletv
```

**Check it.** Ask the person to press Home on the remote (a press sent with
`input keyevent` skips the switch). Then
`adb shell dumpsys activity activities | grep -m1 topResumedActivity` should
name `io.github.cfparrish.simpletv`.

With it on, Home opens Simple TV, holding Home opens the TV's quick settings,
and when Google TV's home screen comes up by itself (the TV turning on, an app
closing) Simple TV opens in its place. Simple TV's own Google TV tile still
opens Google TV's home.

**To undo it:** turn **Simple TV Home button** off in the accessibility
settings, or put back the value that `settings get` printed before (or
`adb shell settings delete secure enabled_accessibility_services` if it was
`null`). Give the Home app back to the holder noted above:
`adb shell cmd role add-role-holder --user 0 android.app.role.HOME <that package>`.

## 11. Simple TV's volume bar (optional)

Some TVs (Sony's among them) draw their volume bar at the bottom of the
screen, over subtitles, and take the remote's volume buttons before any app
can. This step renames those buttons for the remote, so Simple TV's Home
button switch (step 10, which must be on) changes the volume instead and
shows a small bar on the right edge of the screen, in every app. Ask the
person first; skip it if they are happy with the TV's own bar or the sound
plays through a sound bar or receiver.

**Android 14 only.** The commands below call the input service by number,
and the numbers differ between Android versions
(`adb shell getprop ro.build.version.sdk` must print `34`). On another
version, read that version's `IInputManager.aidl`: the methods are numbered
from 1 in the order they are declared, and you need
`getCurrentKeyboardLayoutForInputDevice`,
`setCurrentKeyboardLayoutForInputDevice` and
`removeKeyboardLayoutForInputDevice`. Check the numbering first with a
read-only call: `adb shell service call input 15` must answer with the TV's
keyboard layouts, Simple TV's `volume_bar` among them.

**Find the remote.** `adb shell dumpsys input` lists the input devices.
For the remote (on a Sony, `SONY TV VRC 001` and its infrared receiver
`SONY PMU IR`) note the `Descriptor` and the `vendor` and `product` from
`Identifier`, converted from hexadecimal to decimal.

**Turn it on** (Android 14 answers these layout calls only with this setting
false; it affects nothing else on a TV):

```
adb shell settings put global settings_new_keyboard_ui false
adb shell service call input 19 i32 1 s16 <descriptor> i32 <vendor> i32 <product> s16 io.github.cfparrish.simpletv/io.github.cfparrish.simpletv.VolumeKeys/volume_bar
```

Repeat the second line for each of the remote's devices. `service call input
18 i32 1 s16 <descriptor> i32 <vendor> i32 <product>` should now answer with
the layout's name.

**Check it.** Ask the person to press Volume up, Volume down and Mute on the
remote, and to hold Volume up: Simple TV's bar should show at the right edge,
upper middle, and the TV's own bar should not.

**It depends on the Home button switch.** If the switch is ever turned off
(Android also turns it off when Simple TV is force stopped), the remote's
volume buttons do nothing until it is on again. The Google TV app's remote on
a phone still changes the volume.

**To undo it:**

```
adb shell service call input 22 i32 1 s16 <descriptor> i32 <vendor> i32 <product> s16 io.github.cfparrish.simpletv/io.github.cfparrish.simpletv.VolumeKeys/volume_bar
adb shell settings delete global settings_new_keyboard_ui
```

(the first line for each device), and the buttons are the TV's again.
Uninstalling Simple TV undoes it too.

## 12. Close what step 2 opened

Wireless debugging lets a paired computer control the TV, so turn it off now:
Settings, System, Developer options, **Wireless debugging**, off. In the same
menu, **Revoke debugging authorizations** forgets every computer (you will
pair again next time). You can also turn Developer options off at the top of
that menu; Simple TV and its Home button switch keep working.

The assistant then checks that `adb devices` no longer lists the TV.

## Updating

Download the new release and check it as in step 4, turn wireless debugging
on again and connect (steps 2 and 3; pair again if you revoked the computer),
then:

```sh
adb install -r SimpleTV-armeabi-v7a-release.apk
```

Your apps, pictures, history, Ruh link, Home button switch and volume bar stay.
Then close up as in step 12.

## Removing

If the volume bar is on, undo it first (step 11, "To undo it"); then turn the
Home button switch off and give the Home app back (step 10, "To undo it").
Then remove Simple TV in the TV's Settings, Apps, or with
`adb uninstall io.github.cfparrish.simpletv`. Its pictures folder and settings
go with it.

## If something goes wrong

- **`adb` is not found:** run it from the `platform-tools` folder (step 1),
  as `./platform-tools/adb` or `.\platform-tools\adb.exe`.
- **`adb pair` fails:** the code expires quickly, and the pairing port is not
  the connect port. Open **Pair device with pairing code** again and use the
  new code and port.
- **`adb connect` fails, or the TV is gone after it slept:** the port changes,
  and wireless debugging may have turned itself off. Turn it on again, check
  `adb devices`, and connect to the new port. If the TV no longer accepts the
  computer, pair again.
- **`unauthorized` in `adb devices`:** accept the prompt on the TV.
- **`more than one device/emulator`:** add `-s <serial>`, with the serial from
  `adb devices`.
- **Continue Watching is empty:** allow TV listings (step 6). Only apps that
  publish to Android's Watch Next appear there; Settings, Diagnostics in
  Simple TV shows what each app publishes.
- **Home still opens Google TV:** the switch is off or its entry is missing
  (`adb shell settings get secure enabled_accessibility_services` should
  include Simple TV's), the test used `input keyevent` instead of the remote,
  or a Google TV update changed how Home works. Simple TV is still in the apps
  row.
- **The switch is greyed out, or Android calls it a restricted setting:**
  Simple TV was installed some other way. Remove it and install it over ADB as
  in step 5.
