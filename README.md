# Simple TV

A calm home screen for Google TV and Android TV. Simple TV puts what you are
in the middle of first, shows your apps in the order you choose, and keeps your
own pictures behind it all. There are no ads, no tracking and no sign-in.

![For You: Continue Watching over a painting, with your apps as circles below](docs/images/for-you.png)

It replaces the busy Google TV home screen with three pages you move between
with the remote:

- **For You**: Continue Watching from your apps, your apps as circles (like
  Google TV's apps row), and the shows you have finished or moved on from,
  each with Play, Move back and Remove.
- **New**: new seasons of what you watch, and the rows of new and popular
  titles your video apps publish.
- **Apps**: every app you chose, six to a row.

Behind them, a new picture each time Simple TV opens: three classic paintings,
and any pictures of your own you add. Settings (press Up to the top bar, then
the sliders icon at the top right) is where you choose your apps and your
background.

![New: the focused title fills the top of the screen above its row](docs/images/new.png)

If you use the [Ruh](https://ruhview.com) app, you can also link your account:
your Ruh lists and the week's trending titles appear on the TV, you can rate
titles from the couch, and a show you are caught up on stays in Continue
Watching, dimmed, with the day its next episode comes out.

The screenshots show Simple TV's demo content, not anyone's real viewing.

## Set it up with Claude

Simple TV is not in the Play Store. It installs from a computer on your home
network over ADB, Android's own debugging connection, and the easiest way is to
let an AI assistant that can run commands on your computer do the typing.
[Claude Code](https://claude.com/claude-code) works well, in a terminal, the
Claude desktop app or a code editor. (Claude in a web browser can't reach your
TV.) Open it in any folder and paste:

```text
Set up Simple TV on my TV by following
https://github.com/cfparrish/simpletv/blob/main/SETUP.md. Explain each step
before you run it, and ask me before installing anything on this computer.
```

It gets ADB onto the computer if it is missing (with your OK), connects to the
TV, downloads and checks Simple TV, installs it, and can turn on the Home
button switch for you. You press buttons on the remote, read codes off the TV
and answer yes or no. It takes about 15 minutes.

Doing it yourself? [SETUP.md](SETUP.md) has every step and command; you will
need to be comfortable in a terminal.

## Which TVs

TVs and streaming boxes that run **Google TV or Android TV**, such as Sony,
TCL, Hisense and Philips Google TV sets, and Google TV boxes. It was built and
tested on a Sony BRAVIA running Android 14; reports from other TVs are welcome
as [issues](https://github.com/cfparrish/simpletv/issues).

Samsung (Tizen) and LG (webOS) TVs do not run Android apps, so Simple TV
cannot run on them. A Google TV box plugged into one of those TVs works.

## Make it yours

- **Your apps:** Settings, Apps. Select moves an app between "on your home
  screen" and "also on this TV"; hold Select on an app to move it up or down.
- **Your pictures:** Settings, Background shows where Simple TV's pictures
  folder is and how many pictures it holds (it starts empty). Copy JPEG, PNG
  or WebP pictures into it over ADB (SETUP.md, step 8). You can also choose to
  mix in pictures from what you are watching.
- **The Home button:** Google TV keeps the remote's Home button for itself.
  Turn on "Simple TV Home button" in the TV's Settings, System, Accessibility
  (or let the assistant do it, SETUP.md, step 10), and Home opens Simple TV
  instead; holding Home opens the TV's quick settings. It is off until you turn
  it on.
- **The volume bar (optional):** on TVs whose volume bar sits over the
  subtitles (Sony's, for one), SETUP.md step 11 renames the remote's volume
  buttons so Simple TV changes the volume and shows a small bar on the right
  edge instead, in every app. It needs the Home button switch, and one ADB
  command undoes it.
- **Ruh (optional):** Settings, Ruh account, Connect shows a code to enter in
  the Ruh app on your phone.

![Apps: every app you chose, six to a row](docs/images/apps.png)

## Known limits

- **Continue Watching** shows what your apps publish to Android's Watch Next,
  and not every app publishes there. Google says that interface
  [loses support in the second half of 2027](https://android-developers.googleblog.com/2026/05/increase-google-tv-app-discovery.html),
  so expect the row to thin out as apps move on.
- **Updates are by hand:** there is no Play Store listing and no automatic
  update. Each update repeats the ADB connection (SETUP.md, Updating).
- **The Home button switch** works with Google TV as it behaves today; a
  Google TV update could change that. Simple TV stays in the apps row either
  way.
- **Ruh** is invite-only for now. Everything else works without it.

## Privacy and permissions

- No ads, analytics or tracking. Your viewing history stays on the TV.
- Simple TV asks Android for internet access (to show the pictures your apps
  publish, and for Ruh if you link it), **TV listings** (to read the Continue
  Watching and channel rows your apps publish; Android asks you the first
  time), the quick-settings panel, and "view network connections", which the
  video player that plays previews and trailers uses.
- The Home button is an accessibility service, the most sensitive permission
  an app can have, so it is optional and off by default. It acts only on the
  Home key (and the remote's renamed volume buttons, if you set up the volume
  bar) and on Google TV's home screen, cannot read what is on the screen, and
  keeps nothing.
- Your settings and your Finished history stay on the TV. Backups are off.
- With Ruh linked, the TV keeps one secret, encrypted with a key in Android's
  Keystore (never a password or a sign-in). It shows the lists you pick, and
  receives the names of your other lists, the titles in them and your ratings,
  so it can mark and rate what you watch; it can rate titles and add or remove
  them from your lists. What you watch is matched to your Ruh titles on the TV:
  Ruh learns of a title when you open its panel, and when an app drops a show
  you were watching, when the TV sends Ruh the show's name and the episode you
  were on to learn when the next episode comes out. Ruh looks that up on TMDB
  and keeps nothing of it. Without Ruh linked, nothing is sent. Disconnecting
  in the Ruh app ends the TV's access at once; disconnecting on the TV makes it
  forget the link.
- Open, on a title's panel, opens the app on the TV that has the title, to
  search for it there.

## Build it and change it

Simple TV is free software (GPL 3.0 or later): you may change it and share
your changes under the same license.

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.24.5,
JDK 21 and the Android SDK. Then:

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug      # installs as io.github.cfparrish.simpletv.debug
```

- **Try it without a TV:** on an Android TV emulator or any Android device,
  `flutter run --dart-define=SIMPLE_TV_FIXTURES=true` fills every row with
  sample content.
- **A release build** needs your own signing key: set the `KEYSTORE_FILE`,
  `KEYSTORE_PASSWORD`, `KEY_ALIAS` and `KEY_PASSWORD` environment variables,
  or point `SIGNING_PROPERTIES` at a properties file kept outside the repo
  (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Then run
  `flutter build apk --release`; the APKs land in
  `build/app/outputs/apk/release/`. Without a keystore the release is
  unsigned.
- **Your own app id:** set `APPLICATION_ID` (for example
  `io.github.<you>.simpletv`) so your build installs beside the official one.
  A build signed with a different key cannot update the official app.
- **Ruh:** a build from source has no Ruh features and no backend, unless it
  is given the two `RUH_SUPABASE_*` defines (see
  `lib/simple_tv/ruh/ruh_config.dart`). Only the official releases carry them.
- **What does what:** [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) explains
  the pages, rows, remote holds and rules in detail, and maps the code.
- Pull requests are welcome. Run `flutter analyze` and `flutter test` first.

## Credits and license

Simple TV is free software under the GNU General Public License, version 3 or
later (see [LICENSE](LICENSE)), based on FLauncher by Étienne Fesser and
LTvLauncher by LeanBitLab.

Title details on the Ruh shelves, and the days next episodes come out, come
from TMDB: this product uses the TMDB API but is not endorsed or certified by
TMDB. Streaming availability is from JustWatch. The typeface is Figtree,
copyright 2022 The Figtree Project Authors, under the SIL Open Font License 1.1
(`assets/fonts/`, licence text beside the font). The bundled backgrounds are
paintings by Albert Bierstadt and J. M. W. Turner, in the public domain. The
sample pictures that only the demo mode (`SIMPLE_TV_FIXTURES`) and the
screenshots show are AI-generated. The TMDB logo in `assets/simple_tv/credits/`
is TMDB's; its source and the font's are recorded in `SOURCES.md` beside it.
The same credits are shown in Settings, under About and credits.
