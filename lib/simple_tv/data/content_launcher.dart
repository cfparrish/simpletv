/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'android_platform_bridge.dart';

/// Opens an app by its exact package, or a provider's own playback intent
/// after the native side has checked it resolves to that provider.
class AndroidContentLauncher implements ContentLauncher {
  const AndroidContentLauncher(this.bridge);

  final AndroidPlatformBridge bridge;

  @override
  Future<bool> launchApp(InstalledApp app) async {
    final packageName = app.packageName;
    if (packageName == null) return false;
    try {
      return await bridge.launchPackage(packageName);
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> launchProviderIntent(
    Uri intentUri, {
    required String? expectedPackage,
  }) async {
    if (expectedPackage == null) return false;
    try {
      return await bridge.launchProviderIntent(intentUri, expectedPackage);
    } on PlatformException {
      return false;
    }
  }
}
