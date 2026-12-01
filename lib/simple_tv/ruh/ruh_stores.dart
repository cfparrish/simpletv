/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/services.dart';

import '../data/android_platform_bridge.dart';

/// Small string stores the Ruh feature keeps on the television.
///
/// [SecureStore] holds exactly one thing, the device secret, encrypted with a
/// key in the Android Keystore. [KeyValueStore] without that marker is the
/// app-private plain storage for the cached feed and the link name.

abstract interface class KeyValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

/// Keystore-backed storage. Only the Ruh device secret goes in here.
///
/// `read` answers null only when nothing is stored (or the entry is provably
/// damaged and gone); a store that cannot be reached right now throws
/// [SecureStoreException], and the caller keeps what it has.
abstract interface class SecureStore implements KeyValueStore {}

class SecureStoreException implements Exception {
  const SecureStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// In-memory store for tests and for builds without a native side.
class InMemoryKeyValueStore implements SecureStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

/// AES/GCM under an Android Keystore key, see `secureWrite` in MainActivity.
class AndroidSecureStore implements SecureStore {
  const AndroidSecureStore(this.bridge);

  final AndroidPlatformBridge bridge;

  @override
  Future<String?> read(String key) async {
    try {
      return await bridge.secureRead(key);
    } on PlatformException catch (error) {
      // The Keystore is unavailable, not empty: the entry stays on disk and
      // the cached shelves stay on screen until a later read succeeds.
      throw SecureStoreException('Secure storage unavailable (${error.code})');
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await bridge.secureWrite(key, value);
    } on PlatformException catch (error) {
      throw SecureStoreException('Secure storage unavailable (${error.code})');
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await bridge.secureDelete(key);
    } on PlatformException {
      // Nothing to keep: a failed delete of a missing entry is still deleted.
    }
  }
}

/// Plain files under the app's private files directory.
class AndroidPrivateFileStore implements KeyValueStore {
  const AndroidPrivateFileStore(this.bridge);

  final AndroidPlatformBridge bridge;

  @override
  Future<String?> read(String key) async {
    try {
      return await bridge.privateFileRead(key);
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) =>
      bridge.privateFileWrite(key, value);

  @override
  Future<void> delete(String key) async {
    try {
      await bridge.privateFileDelete(key);
    } on PlatformException {
      // See AndroidSecureStore.delete.
    }
  }
}
