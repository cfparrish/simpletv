/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/services.dart';

import '../domain/repositories.dart';
import '../ruh/ruh_models.dart';
import 'android_platform_bridge.dart';

/// The television's own services: the system search for a
/// title, the YouTube app for a validated video id, the system settings and
/// this launcher's version. Every input is checked here and again natively.
class AndroidSystemServices implements SystemServices {
  const AndroidSystemServices(this.bridge);

  final AndroidPlatformBridge bridge;

  static const _maxSearchQueryLength = 200;

  @override
  Future<bool> openSystemSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return false;
    final bounded = trimmed.length > _maxSearchQueryLength
        ? trimmed.substring(0, _maxSearchQueryLength)
        : trimmed;
    try {
      return await bridge.openSystemSearch(bounded);
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> playYouTubeTrailer(String videoId) async {
    // Checked here and again natively: only a YouTube id ever becomes a
    // launch.
    if (!youtubeVideoIdPattern.hasMatch(videoId)) return false;
    try {
      return await bridge.playYouTubeTrailer(videoId);
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> searchYouTubeTrailer(String title) async {
    // The title is the only input; the native side cleans it again and
    // builds the search address itself.
    final trimmed = title.trim();
    if (trimmed.isEmpty) return false;
    final bounded = trimmed.length > _maxSearchQueryLength
        ? trimmed.substring(0, _maxSearchQueryLength)
        : trimmed;
    try {
      return await bridge.searchYouTubeTrailer(bounded);
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openSystemSettings() async {
    try {
      return await bridge.openSystemSettings();
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openQuickSettings() async {
    try {
      return await bridge.openQuickSettings();
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<String?> appVersion() async {
    try {
      return await bridge.getAppVersion();
    } on PlatformException {
      return null;
    }
  }
}
