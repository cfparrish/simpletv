# How Simple TV works

What Simple TV does and why, in detail, for anyone changing it. The
[README](../README.md) covers installing and using it, and
[SETUP.md](../SETUP.md) the installation itself.

The interface is drawn on a 1920 by 1080 logical surface and also adapts to
1280 by 720. It was designed for a 16:9 4K television.

## The three pages

Three destinations, all driven by the remote:

- **For You**: profile-current Continue Watching, the approved app rail, and a
  device-wide Finished-or-moved-on archive observed on this TV, where a card
  can be played, moved back or removed.
- **New**: the lists a linked Ruh account sends to this TV (see below), then a
  high-confidence New seasons for you row when a provider labels episode one of
  season two or later as new, followed by the non-empty preview channels
  published by the home screen's video apps. The focused card fills a hero at
  the top of the page: a full-bleed billboard when its art is wide, a framed
  square or portrait picture over a wash of its own colours when it is not,
  and the title alone when there is no art; a provider program's preview
  plays in the art's place after a short dwell. A long title steps down in
  size, and the synopsis gives up lines, before the text would reach the
  first shelf.
- **Apps**: the TV apps the viewer chooses, in the viewer's order, six to a
  row, each drawn as its own icon in a circle (the icon Android hands the
  launcher, cut to a circle the way Google TV's apps row draws it) with the
  TV's name for it underneath. For You's app row shows the same circles,
  smaller, with the names while the row has focus. An app without an icon is
  its initial on a colour. Nothing is fetched from the internet to draw them.

## Choosing the apps

Settings, Apps chooses them: two lists side by side, the apps shown (in
order) and the rest of the TV's apps (by name). Select moves an app to the
other list; holding Select on a shown app picks it up, Up and Down move it,
and Select or Back puts it down. Each change is kept on the TV at once.
Before any choice the home screen shows the streaming services the launcher
knows that the TV has, in the service list's order, then Google TV's own home
screen; an app installed later waits in the second list until it is chosen.
The chosen apps are also the ones whose preview channels fill New.

## The background

The background is a new picture with each fresh open (the TV waking, the
screensaver ending, or Simple TV opened from the apps row), and every picture
has its turn before any comes round again: the bundled paintings, then the
viewer's own pictures, in order. Settings, Background chooses between the
pictures alone (the default) and the pictures with, every other time, a
picture from Continue Watching.

Simple TV's pictures folder on the TV starts empty:
`Android/data/<app id>/files/Backgrounds` (Settings, Background shows its full
path and how many pictures it holds). Copy JPEG, PNG or WebP pictures there
(up to 200, of 30 MB each at most) over ADB, for example
`adb push picture.jpg /sdcard/Android/data/<app id>/files/Backgrounds/`;
they are shown in name order and join the rotation from the next fresh open.
Size them to the screen (1920 by 1080 on a 1080p TV interface): only the
picture on screen is ever decoded, so the number of pictures costs storage,
not speed.

## Settings

A Settings glyph in the header (Up from the top bar) opens Settings: a list on
the left (the Ruh account, Apps, Background, Diagnostics, the television's own
settings, About and credits) and the focused row's content on the right. The whole launcher
is set in Figtree.

## What Simple TV does and does not do

- No ads, analytics, telemetry, or general-purpose network integrations. Internet
  access is used only for exact artwork and preview-video URLs published in local
  Android TV provider rows and, in a build configured for it, the Ruh catalog
  feed described below (one host, https only) and the title pictures it names
  (TMDB's image server). Artwork has strict redirect,
  address, size, decode, timeout, and private-cache limits; preview video
  streams directly and is never downloaded into the launcher cache. Cleartext
  traffic remains disabled.
- Provider data is read-only. Simple TV never deletes or changes another
  provider's Watch Next or preview-channel rows.
- No boot receiver, notification access, or automatic
  system/default-launcher changes, and no overlay except the optional volume
  bar below.
- One accessibility service, the Home button, which stays off until the viewer
  turns it on in the TV's accessibility settings. Google TV keeps the Home
  button for its own home screen whatever the TV's Home app setting says; with
  this on, a press of Home opens Simple TV and a hold opens the TV's quick
  settings, and when Google TV's home screen comes up by itself (the TV turning
  on, an app closing back to it) Simple TV opens in its place. It leaves Google
  TV alone when Simple TV opened it (the Google TV tile), hears window changes
  from Google TV's launcher only, and cannot read what is on the screen. Turning it off restores the TV's own
  behaviour. SETUP.md, step 10, turns it on from the TV's settings or over
  ADB, and covers undoing it.
- The volume bar (optional, SETUP.md step 11). Some TVs take the remote's
  volume buttons before any accessibility service sees them, and draw their
  own bar over the subtitles. Simple TV offers a keyboard layout
  (`VolumeKeys`) that, once assigned to the remote over ADB, renames Mute,
  Volume down and Volume up to F10, F11 and F12; the TV no longer takes them,
  and the Home button service changes the music volume itself (without
  asking for the system's bar) and draws a small bar on the right edge as an
  accessibility overlay, gone two seconds after the last press. A held button
  steps every 90 ms after 400 ms, since Android makes key repeats only after
  accessibility services have seen a press. A keyboard's own F10 to F12 are
  left alone.
- Local preferences and watch history stay on the TV. With a Ruh account
  linked, the ratings and list changes made on the TV go to that account;
  nothing about what is watched does.
- Android's runtime TV-listings permission is requested so public Watch Next and
  preview-channel rows can populate; protected Google account history is not
  scraped or imported.
- App discovery and launch use exact package IDs found on the TV; labels
  are never guessed into package names.

## Ruh on the TV

A Ruh account can send some of its lists to the television. Each list becomes
a shelf at the top of New, in the order chosen on the phone, with the items in
the list's own order. A card is the title's wide picture with its name written
at its foot, or, for a title with only a poster, a narrower card of the
poster. Its corner says where the title can be watched before it is focused:
the apps on this TV that include it (at most two, as small versions of their
icons), a plus when only services this TV lacks include it, or a quiet price
tag when it can only be rented or bought in a store app this TV has. The
services are matched to the TV's apps by name, for these marks and for the app
the title's panel opens. A focused title fills the hero at the top of New (its
backdrop as a billboard, or its poster framed when there is no backdrop), which
names each service once, whatever its plan or the storefront that resells it.
Select on a card opens a panel with the title, year, runtime or season count,
where it streams (or rents or sells) and its buttons: **Open** opens the app
on this television that streams the title (or, failing that, one that rents or
sells it), where the viewer searches for it, and a title no app here has gets
no Open; and
**Trailer** plays the title's trailer in the YouTube app by the video id the
feed names, or, when the feed names no usable video, opens the YouTube app on
a search for the title's trailer. The feed never carries an intent or a URL;
every launch is built on the TV from the title and a validated YouTube video
id, and each checks that something on the TV handles it before starting.
On a linked TV the panel also has **Rate** (a row of 1 to 10 on the account's
score) and **Lists** (the account's lists, the ones holding the title first;
Select adds the title or takes it off at once).

The feature exists only in a build given both defines:

```powershell
flutter build apk --debug --target-platform android-arm --no-pub `
  --dart-define=RUH_SUPABASE_URL=https://<project>.supabase.co `
  --dart-define=RUH_SUPABASE_ANON_KEY=<publishable key>
```

Without them there is no Ruh row in Settings, no shelf and no network call: the
open-source build runs with no backend at all. The URL and the publishable key
are never written into the source tree.

Linking: Settings, Ruh account, Connect shows an eight-character code with the
steps beside it. In the Ruh app: Me, the menu, TV, then Connect a TV. The television polls until the phone approves
(every few seconds, as the server asks), fetches a new code when one expires,
and waits when the server asks it to. On approval it keeps one device secret,
encrypted with a key in the Android Keystore and stored in app-private storage;
apart from the cached feed described below, nothing else about the account is
kept. Disconnect, on the TV or on the phone,
forgets the secret and the cached shelves.

Refreshing: the last good feed is kept on disk so New fills in at once after a
restart. The TV asks again when the launcher comes back to the front and
whenever the feed is older than the interval the server names, sends the version
it already has, and keeps what it has when the server answers that nothing
changed. A rate-limit answer stops every request until the server's wait has
passed. Where-to-watch data is renewed on the server about monthly; the TV never
asks for a refresh of it and shows the date it was last checked. Diagnostics,
inside Settings, shows the connection, the last fetch, the shelf and item counts
and the last error.

## Trending and the Ruh dot

On a linked TV the week's trending titles come as two rows: **Trending on your
services** (titles an app on this TV includes or plays free) and **Trending to
buy** (titles a store app here rents or sells). Each keeps TMDB's order, and a
title neither row can offer is left out. They lead New, ahead of the Ruh lists,
and the first also sits right under Continue Watching on For You. The server
renews them twice a week, and every trending title is a Ruh title, so its panel
offers Rate and Lists.

Continue Watching and Finished cards whose titles the TV matches, by name, to
the account's Ruh titles carry a small dot. Select on one opens the panel with
Rate and Lists and the card's own move to the other row. The matching happens
on the TV; Ruh learns of a title only when its panel is opened, to show the
account's score and lists for it.

## Refreshing, Back and Home

Watch Next and New refresh whenever Android reports a TV-provider change and
whenever Simple TV resumes after a provider app was opened. Next-episode and
new-episode rows are included when the service publishes them; the launcher does
not guess an episode or scrape provider accounts when a service publishes none.
Back, or a single Home press from another app, returns to exactly the
destination, row and card the viewer left (the provider rows refresh in place;
a card the refresh removed hands focus to its row's remembered position). Home
pressed while Simple TV is already in front goes to For You at the top, and
so does opening Simple TV from outside (the TV's own apps row, or any
launcher icon) and coming back after the screen went off, the television slept
or the screensaver ran. The two are told apart on the Android side: the
launcher notes each app, search or settings screen it starts, forgets that
when the screen goes off or the screensaver starts, and when it is next in
front, a note means "returned" and no note means "opened".

## Continue Watching and New

Watch Next comes directly from Android's public `TvContract.WatchNextPrograms`
table, populated by the installed services. It is not scraped from Google TV
and is not Google's final recommendation ranking.
Continue Watching remains provider-owned but is ordered by the newest of the
provider engagement timestamp and a small, bounded launcher-local meaningful
activity timestamp. Meaningful activity is a launch, real playback advance,
provider kind change, or a newly observed item; a provider refresh alone never
makes an item recent. A known movie or season-one episode-one is withheld when
its provider reports less than two minutes of Continue playback. Next and New
episode entries are never removed by that short-start rule, and missing
type/episode metadata is never guessed. Continue Watching also shows the
cards Simple TV holds after their apps dropped them (see Finished or moved
on).
New shows every non-empty preview channel from the home screen's video apps.
Watchlist/My List rows are left out: on the TVs tested they did not reflect the
viewer's actual saved lists. Repeated provider/title records are merged, and channels with identical
published content are collapsed even when a provider gives them different names.
When a provider exposes both Trending and Top 10, Trending wins so the same app
does not occupy two equivalent discovery shelves. YouTube's Trending channel is
left out: it has little to do with what the viewer watches.
The provider channel's `browsable` flag is not used as a content filter: on the
TVs tested it reflects Google TV's own visibility preferences, while valid dynamic
channels such as YouTube Trending and ESPN Live can remain publicly readable.
Spotify remains in Apps but is excluded from New. Diagnostics (in Settings)
reports Watch Next, public saved-item, preview-channel, preview-program, and
preview-video counts for every approved service so provider support can be
verified per TV, and names the error when the last provider read failed.

## Remote holds and focus

Remote holds are tracked above individual cards so focus can move on the first
key-down without cancelling the hold. A 720 ms Left hold resets the active row;
a 720 ms Up hold returns to the current destination tab. Tap-then-hold works,
while separate rapid taps remain ordinary navigation. Every vertical move
anchors the destination's focused row to one stable shelf slot and restores that
row's remembered horizontal item. Programmatic row returns reveal the target
card in that row's own horizontal viewport; Left hold first materializes a lazy
offscreen card when necessary, then focuses it. Navigation-bar mode routes
Left/Right directly between tabs and performs no provider or storage work.

## Finished or moved on

Finished or moved on stores bounded local metadata, not video: each entry
keeps the Watch Next row it came from (the episode, where it stopped, the
app's own link). Simple TV sees only the rows apps publish, so a card is in
one row at a time and moves by these rules:

- A movie its app still lists in its credits (its last ten minutes, once it
  is 85 percent in, or 95 percent) is Finished at once. A pause short of
  that is not an ending.
- A row its app stops listing stays in Continue Watching for 24 hours, held by
  Simple TV, because apps drop a finished episode before they add the next
  and drop and re-add rows. Then a movie last seen at 90 percent or more is
  Finished (at once, without the wait: the app dropping it near its end says
  it ended), a series whose last episode was seen there is Caught up, and
  anything else is Stopped where it was ("Stopped at S2 · E5").
- With Ruh linked, a show its app drops is asked about once, at the drop: the
  TV sends Ruh the show's name (and the Ruh show it matches, if any) and the
  episode the viewer was on, and Ruh's `tv-episodes` function answers with
  that season's episodes and their days, read from TMDB at the time and not
  stored. If the viewer was at the end of the episode, or on the newest one
  out (some apps save the place only now and then and drop the row once it
  is watched), and the next episode comes out within three weeks, the card
  stays in Continue Watching: dimmed, with the day on it ("E9 · Tomorrow",
  "E3 · Jan 3"), never as the first card, and playing the episode it was on.
  When the app lists the next episode its own card takes over; a card whose
  episode is out but not listed reads "E3 is out" from the day after, and two
  weeks later the show counts as moved on. A season's last episode, a longer
  break, or no answer leaves the rules above. A failed ask is tried again an
  hour later, and shows Simple TV filed under Finished before an account was
  linked are asked about once. Without Ruh, nothing is asked.
- A short start (a movie or a season-one episode-one played for under two
  minutes) stays out of Continue Watching and is moved on a week after it was
  first seen, unless it is watched further.
- Nothing moves when the same title is listed under another row (same app,
  same kind, same name once "(4K UHD)" or "Season 2" are set aside), or when
  an app's rows vanish together (a sign-out or a profile switch).
- A card goes back to Continue Watching as soon as its app lists something
  new for it: another episode, the title again after the app dropped it, or
  the title played on. A finished movie listed again at its end stays.

While another app is in front, Simple TV notes where the rows have got to
(one read of Watch Next when an app changes its rows, nothing drawn and
nothing decided), so a title watched to its end is judged by how far it got.

Select on a Finished card opens its panel: Play opens the app's own link
(most apps resume where it stopped; if the app refuses the link, the app
itself opens instead), Move back puts it back in Continue
Watching at the episode it had (held by Simple TV until the app lists the
title again, if the app no longer does), and Remove clears it from the row
without putting it in Continue Watching.

## The service list

`assets/simple_tv/service-packages.json` lists the streaming services Simple
TV knows, with their apps' package names, captured from a TV's read-only
Diagnostics view (Settings, Diagnostics). A service may list the package names
its app has on other TVs (Apple TV has one build for Sony and another for the
rest). The list decides only the first choice of apps and the where-to-watch
marks; any app on the TV can be shown from Settings, Apps. Diagnostics is also
the place to check what a TV's apps publish.

## Test builds and the brand assets

Many TVs run a 32-bit `armeabi-v7a` Android userspace even on a 64-bit chip
(`adb shell getprop ro.product.cpu.abi` says which). For one of those, build a
test APK for `android-arm`:

```powershell
flutter build apk --debug --target-platform android-arm --no-pub
```

Full-resolution brand sources are kept in `branding/`. Re-render the Android TV
banner and density-specific launcher icons after changing either source:

```powershell
.\tool\render_android_brand_assets.ps1
```

## Code map

The Android bridge lives in
`android/app/src/main/java/io/github/cfparrish/simpletv/`: `MainActivity` owns the
channels, threading and lifecycle, and one class per job does the work (the
provider reader, the launchable apps, the artwork reader, the launches, the
secure store, the private files, diagnostics). Flutter platform adapters live
under `lib/simple_tv/data/`, one file per repository with the composition
root in `production_repositories.dart`; the Ruh feed (config, models, client,
secret storage, link flow and cached repository) under `lib/simple_tv/ruh/`;
and the interface under `lib/simple_tv/presentation/`: the home screen, its
remote-focus controller, `pages/` (For You, New, Apps), `new_detail/` (the
hero and the preview), `cards/`, `chrome/`, `dialogs/`, the title panel and
Settings. `tv_design.dart` holds the tokens and the typeface helper.

Saved data: every shared-preference key starts with `simple_tv.`, and the
secure store's file and Keystore alias and the private files folder use the
same name. Renaming any of them would lose what an existing install has saved.
