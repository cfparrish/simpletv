// WHAT: which of the TV's apps the home screen shows, and in what order.
// The first time: the known services the TV has, in the service list's
// order (a service found by any of its package names, the main one
// first), then Google TV, with every other app waiting by name, and that
// choice is saved. After a choice: exactly the apps chosen, in their order;
// an app no longer on the TV drops out and one installed later waits. Each
// app carries the TV's own name for it and when it was last updated. New's
// rows follow the same apps, never Google TV's own. A hidden app still
// counts as one of the TV's apps for the cards' where-to-watch marks. A TV
// that does not list its apps is reported, not shown as an empty choice.
// WHY: anyone setting Simple TV up chooses which of their TV's apps it
// shows, in Settings, Apps.
// USED BY: lib/simple_tv/data/installed_apps_repository.dart
// (AppChoiceStore, AndroidInstalledAppsRepository),
// lib/simple_tv/data/service_catalog.dart (packageNames, serviceFor),
// lib/simple_tv/presentation/home_controller.dart (installedApps).

import 'package:simple_tv_launcher/simple_tv/data/android_platform_bridge.dart';
import 'package:simple_tv_launcher/simple_tv/data/fixture_repositories.dart';
import 'package:simple_tv_launcher/simple_tv/data/installed_apps_repository.dart';
import 'package:simple_tv_launcher/simple_tv/data/service_catalog.dart';
import 'package:simple_tv_launcher/simple_tv/presentation/home_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const googleTv = 'com.google.android.apps.tv.launcherx';
  const catalog = ServiceCatalog([
    ConfiguredService(
      id: 'netflix',
      label: 'Netflix',
      packageName: 'com.netflix.ninja',
    ),
    ConfiguredService(
      id: 'apple-tv',
      label: 'Apple TV',
      packageName: 'com.apple.atve.sony.appletv',
      otherPackageNames: ['com.apple.atve.androidtv.appletv'],
    ),
    ConfiguredService(id: 'max', label: 'Max', packageName: 'com.wbd.stream'),
  ]);

  Map<String, Object?> row(
    String packageName,
    String label, {
    int updatedAt = 0,
  }) =>
      {'packageName': packageName, 'label': label, 'updatedAt': updatedAt};

  late SharedPreferences preferences;
  late AppChoiceStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    store = AppChoiceStore(preferences, catalog);
  });

  AndroidInstalledAppsRepository repository(List<Map<String, Object?>> rows) =>
      AndroidInstalledAppsRepository(_Bridge(rows), catalog, store);

  final tv = [
    row('com.crunchyroll.crunchyroid', 'Crunchyroll'),
    row('com.wbd.stream', 'HBO Max', updatedAt: 1700),
    row(googleTv, 'Google TV Home'),
    row('com.apple.atve.androidtv.appletv', 'Apple TV'),
    row('com.netflix.ninja', 'Netflix'),
    row('tv.pluto.android', 'Pluto TV'),
  ];

  test('the first time: the known services, in order, then Google TV, saved',
      () async {
    final choice = await repository(tv).loadChoice();
    expect(
      [for (final app in choice.shown) app.id],
      ['netflix', 'apple-tv', 'max', 'google-tv'],
    );
    expect(
      [for (final app in choice.others) app.label],
      ['Crunchyroll', 'Pluto TV'],
      reason: 'every other app waits, by name',
    );
    expect(
      store.saved,
      [
        'com.netflix.ninja',
        'com.apple.atve.androidtv.appletv',
        'com.wbd.stream',
        googleTv,
      ],
      reason: 'the first choice is saved at once',
    );
  });

  test('a known service installed after the first look waits', () async {
    await repository([row('com.netflix.ninja', 'Netflix')]).loadChoice();
    final later = await repository([
      row('com.netflix.ninja', 'Netflix'),
      row('com.wbd.stream', 'HBO Max'),
    ]).loadChoice();
    expect([for (final app in later.shown) app.id], ['netflix']);
    expect([for (final app in later.others) app.id], ['max']);
  });

  test('Apple TV is found by the package name it has on other TVs', () async {
    final choice = await repository(tv).loadChoice();
    final apple = choice.shown.firstWhere((app) => app.id == 'apple-tv');
    expect(apple.packageName, 'com.apple.atve.androidtv.appletv');
  });

  test("with both Apple TV builds, the service is the main package", () async {
    final choice = await repository([
      row('com.apple.atve.androidtv.appletv', 'Apple TV'),
      row('com.apple.atve.sony.appletv', 'Apple TV (Sony)'),
    ]).loadChoice();
    final all = [...choice.shown, ...choice.others];
    expect(
      all.firstWhere((app) => app.id == 'apple-tv').packageName,
      'com.apple.atve.sony.appletv',
    );
    expect(
      all.map((app) => app.id),
      contains('com.apple.atve.androidtv.appletv'),
      reason: 'the other build goes by its package name',
    );
  });

  test("each app carries the TV's name for it and its update time", () async {
    final max = (await repository(tv).loadApprovedApps())
        .firstWhere((app) => app.id == 'max');
    expect(max.label, 'HBO Max');
    expect(max.updatedAt, 1700);
    final crunchyroll = (await repository(tv).loadChoice())
        .others
        .firstWhere((app) => app.label == 'Crunchyroll');
    expect(
      crunchyroll.id,
      'com.crunchyroll.crunchyroid',
      reason: 'an app the launcher does not know goes by its package',
    );
  });

  test('a saved choice is kept in order; gone apps drop, new ones wait',
      () async {
    await repository(tv).saveShown([
      'tv.pluto.android',
      'com.netflix.ninja',
      'com.gone.app',
    ]);
    final later = [...tv, row('com.tubitv', 'Tubi')];
    final choice = await repository(later).loadChoice();
    expect(
      [for (final app in choice.shown) app.label],
      ['Pluto TV', 'Netflix'],
    );
    expect(
      [for (final app in choice.others) app.label],
      ['Apple TV', 'Crunchyroll', 'Google TV', 'HBO Max', 'Tubi'],
    );
  });

  test("New's apps: the choice once saved, the known services before",
      () async {
    expect(store.packagesInOrder(), [
      'com.netflix.ninja',
      'com.apple.atve.sony.appletv',
      'com.apple.atve.androidtv.appletv',
      'com.wbd.stream',
    ]);
    await store.save(['tv.pluto.android', googleTv, 'com.netflix.ninja']);
    expect(
      store.packagesInOrder(),
      ['tv.pluto.android', 'com.netflix.ninja'],
      reason: "never Google TV's own home",
    );
  });

  test("a hidden app still counts for the cards' where-to-watch marks",
      () async {
    final fixtures = createFixtureDependencies();
    await fixtures.appChoice!.saveShown(['fixture.prime-video']);
    final home = HomeController(fixtures);
    addTearDown(home.dispose);
    await home.load();
    expect([for (final app in home.apps) app.id], ['fixture-prime-video']);
    expect(
      [for (final app in home.installedApps) app.id],
      containsAll(['fixture-prime-video', 'fixture-netflix', 'fixture-tubi']),
    );
  });

  test('a TV that does not list its apps is reported, and shows none',
      () async {
    final failing = AndroidInstalledAppsRepository(
      _Bridge(const [], fails: true),
      catalog,
      store,
    );
    await expectLater(failing.loadChoice(), throwsA(isA<PlatformException>()));
    expect(await failing.loadApprovedApps(), isEmpty);
    expect(store.saved, isNull, reason: 'nothing saved from a failed look');
  });
}

class _Bridge implements AndroidPlatformBridge {
  _Bridge(this.rows, {this.fails = false});

  final List<Map<String, Object?>> rows;
  final bool fails;

  @override
  Future<List<Map<String, Object?>>> getLaunchableApps() async {
    if (fails) throw PlatformException(code: 'unavailable');
    return rows;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
