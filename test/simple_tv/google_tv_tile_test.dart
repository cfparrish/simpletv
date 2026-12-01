// WHAT: Google TV's own home screen is the last app before the viewer
// chooses, after the known services in their order, named "Google TV"; a
// TV without it has no such app.
// WHY: with Simple TV as the TV's Home app, the viewer needs a way
// back to Google TV's own home screen.
// USED BY: lib/simple_tv/data/installed_apps_repository.dart; the
// Android side lists it (LaunchableApps) and opens it (SystemLaunches).

import 'package:simple_tv_launcher/simple_tv/data/android_platform_bridge.dart';
import 'package:simple_tv_launcher/simple_tv/data/installed_apps_repository.dart';
import 'package:simple_tv_launcher/simple_tv/data/service_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const catalog = ServiceCatalog([
    ConfiguredService(
      id: 'netflix',
      label: 'Netflix',
      packageName: 'com.netflix.ninja',
    ),
    ConfiguredService(id: 'max', label: 'Max', packageName: 'com.wbd.stream'),
  ]);
  Map<String, Object?> row(String packageName) =>
      {'packageName': packageName, 'label': packageName};

  Future<AndroidInstalledAppsRepository> repository(
    List<Map<String, Object?>> rows,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    return AndroidInstalledAppsRepository(
      _Bridge(rows),
      catalog,
      AppChoiceStore(preferences, catalog),
    );
  }

  test('Google TV comes last, after the services in their order', () async {
    final apps = await (await repository([
      row('com.google.android.apps.tv.launcherx'),
      row('com.wbd.stream'),
      row('com.netflix.ninja'),
    ]))
        .loadApprovedApps();
    expect([for (final app in apps) app.id], ['netflix', 'max', 'google-tv']);
    expect(apps.last.label, 'Google TV');
    expect(apps.last.packageName, 'com.google.android.apps.tv.launcherx');
  });

  test('a TV without Google TV home has no app for it', () async {
    final apps =
        await (await repository([row('com.netflix.ninja')])).loadApprovedApps();
    expect([for (final app in apps) app.id], ['netflix']);
  });
}

class _Bridge implements AndroidPlatformBridge {
  _Bridge(this.rows);

  final List<Map<String, Object?>> rows;

  @override
  Future<List<Map<String, Object?>>> getLaunchableApps() async => rows;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
