/* Simple TV - narrow Android platform transport. GPL-3.0-or-later */

import 'package:flutter/services.dart';

class LocalArtworkData {
  const LocalArtworkData({
    required this.bytes,
    this.aspectRatio,
    this.width,
    this.height,
  });

  final Uint8List bytes;
  final double? aspectRatio;
  final int? width;
  final int? height;
}

class AndroidPlatformBridge {
  const AndroidPlatformBridge();

  static const _channel =
      MethodChannel('io.github.cfparrish.simpletv/platform');
  static const _contentEvents =
      EventChannel('io.github.cfparrish.simpletv/content_changes');
  static const _homeIntentEvents =
      EventChannel('io.github.cfparrish.simpletv/home_intents');

  Stream<String> get contentChanges => _contentEvents
      .receiveBroadcastStream()
      .where((event) => event is String)
      .cast<String>();

  /// `alreadyHome` when the Home button is pressed while the launcher is
  /// already resumed and in front (see `onNewIntent` in MainActivity);
  /// `opened` when the launcher comes to the front other than back from
  /// something it started: opened from outside, or after the screen went off
  /// or the screensaver ran (see Landing.java).
  Stream<String> get homeIntents => _homeIntentEvents
      .receiveBroadcastStream()
      .where((event) => event is String)
      .cast<String>();

  Future<bool> requestTvListingsPermission() async =>
      await _channel.invokeMethod<bool>('requestTvListingsPermission') ?? false;

  Future<List<Map<String, Object?>>> getLaunchableApps() async =>
      _mapList(await _channel.invokeListMethod<Object?>('getLaunchableApps'));

  /// Simple TV's pictures folder on the TV (Android/data/<app id>/files/
  /// Backgrounds), created when missing; null when the TV has no storage
  /// for it.
  Future<String?> getBackgroundsFolder() =>
      _channel.invokeMethod<String>('getBackgroundsFolder');

  /// [packageName]'s own icon as a square PNG of [size] pixels, drawn the
  /// way Google TV draws it before cutting the circle; null when the TV
  /// lists no such app (see LaunchableApps.getAppIcon).
  Future<Uint8List?> getAppIcon(String packageName, {int size = 256}) =>
      _channel.invokeMethod<Uint8List>(
        'getAppIcon',
        {'packageName': packageName, 'size': size},
      );

  Future<List<Map<String, Object?>>> getWatchNextPrograms(
    List<String> packages,
  ) async =>
      _mapList(
        await _channel.invokeListMethod<Object?>(
          'getWatchNextPrograms',
          {'packages': packages},
        ),
      );

  Future<List<Map<String, Object?>>> getDeviceWatchNextPrograms() async =>
      _mapList(
        await _channel.invokeListMethod<Object?>('getDeviceWatchNextPrograms'),
      );

  Future<List<Map<String, Object?>>> getPreviewChannels(List<String> packages,
          {List<String> titlePhrases = const []}) async =>
      _mapList(
        await _channel.invokeListMethod<Object?>(
          'getPreviewChannels',
          {
            'packages': packages,
            'titlePhrases': titlePhrases,
          },
        ),
      );

  Future<LocalArtworkData?> readArtwork(Uri? uri) async {
    if (uri == null) return null;
    final result = await _channel.invokeMapMethod<String, Object?>(
      'readArtwork',
      {'uri': uri.toString()},
    );
    final bytes = _bytes(result?['bytes']);
    if (bytes == null || bytes.isEmpty) return null;
    final width = _integer(result?['width']);
    final height = _integer(result?['height']);
    return LocalArtworkData(
      bytes: bytes,
      aspectRatio:
          width != null && height != null && height > 0 ? width / height : null,
      width: width,
      height: height,
    );
  }

  Future<Map<String, Object?>> getDiagnostics() async =>
      Map<String, Object?>.from(
        await _channel.invokeMapMethod<String, Object?>('getDiagnostics') ??
            const {},
      );

  Future<bool> launchPackage(String packageName) async =>
      await _channel.invokeMethod<bool>(
        'launchPackage',
        {'packageName': packageName},
      ) ??
      false;

  Future<bool> launchProviderIntent(
    Uri intentUri,
    String expectedPackage,
  ) async =>
      await _channel.invokeMethod<bool>(
        'launchProviderIntent',
        {
          'intentUri': intentUri.toString(),
          'expectedPackage': expectedPackage,
        },
      ) ??
      false;

  /// Keystore-backed storage for the one device secret; see MainActivity.
  Future<void> secureWrite(String key, String value) =>
      _channel.invokeMethod<void>('secureWrite', {'key': key, 'value': value});

  Future<String?> secureRead(String key) =>
      _channel.invokeMethod<String>('secureRead', {'key': key});

  Future<void> secureDelete(String key) =>
      _channel.invokeMethod<void>('secureDelete', {'key': key});

  /// Plain text files in the app's private files directory.
  Future<void> privateFileWrite(String name, String contents) =>
      _channel.invokeMethod<void>(
        'privateFileWrite',
        {'name': name, 'contents': contents},
      );

  Future<String?> privateFileRead(String name) =>
      _channel.invokeMethod<String>('privateFileRead', {'name': name});

  Future<void> privateFileDelete(String name) =>
      _channel.invokeMethod<void>('privateFileDelete', {'name': name});

  Future<String?> getAppVersion() =>
      _channel.invokeMethod<String>('getAppVersion');

  Future<bool> openSystemSearch(String query) async =>
      await _channel.invokeMethod<bool>(
        'openSystemSearch',
        {'query': query},
      ) ??
      false;

  Future<bool> playYouTubeTrailer(String videoId) async =>
      await _channel.invokeMethod<bool>(
        'playYouTubeTrailer',
        {'videoId': videoId},
      ) ??
      false;

  Future<bool> searchYouTubeTrailer(String title) async =>
      await _channel.invokeMethod<bool>(
        'searchYouTubeTrailer',
        {'title': title},
      ) ??
      false;

  Future<bool> openSystemSettings() async =>
      await _channel.invokeMethod<bool>('openSystemSettings') ?? false;

  Future<bool> openQuickSettings() async =>
      await _channel.invokeMethod<bool>('openQuickSettings') ?? false;

  static List<Map<String, Object?>> _mapList(List<Object?>? values) =>
      values
          ?.whereType<Map<Object?, Object?>>()
          .map(
            (value) => value.map(
              (key, item) => MapEntry(key.toString(), item),
            ),
          )
          .toList(growable: false) ??
      const [];

  static Uint8List? bytes(Object? value) => _bytes(value);

  static List<Map<String, Object?>> maps(Object? value) =>
      _mapList(value is List<Object?> ? value : null);

  static int? integer(Object? value) => _integer(value);

  static Uint8List? _bytes(Object? value) {
    if (value is Uint8List) {
      return value;
    }
    if (value is List) {
      return Uint8List.fromList(value.whereType<int>().toList());
    }
    return null;
  }

  static int? _integer(Object? value) => value is num ? value.toInt() : null;
}
