/* Simple TV - GPL-3.0-or-later */

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import '../../domain/models.dart';

/// The preview URIs the player may open: a provider's https stream or a
/// content URI it shares. Anything else keeps the artwork.
bool canPlayPreview(Uri? uri) =>
    uri != null && (uri.scheme == 'https' || uri.scheme == 'content');

/// The motion preview of the New detail stage: after a dwell on a
/// selected item its exact provider preview plays, unmuted; after ten
/// seconds of playback it fills the screen until a direction key returns.
/// One decoder at a time; it is disposed on every item change.
///
/// Listeners are told whenever what the stage should draw changes.
class PreviewController extends ChangeNotifier {
  PreviewController({
    this.dwell = const Duration(seconds: 2),
    this.fullScreenAfter = const Duration(seconds: 10),
  });

  final Duration dwell;
  final Duration fullScreenAfter;

  Timer? _dwellTimer;
  VideoPlayerController? _player;
  String? _playerItemId;
  ArrivalItem? _item;
  bool _previewsEnabled = false;
  bool _previewFailed = false;
  bool _fullScreen = false;
  bool _fullScreenDismissed = false;
  // Set while an app is being opened or the launcher is not in front. No
  // preview is scheduled or started until the launcher is back in front or
  // the viewer moves to another item.
  bool _suspended = false;
  bool _shown = false;
  bool _disposed = false;

  /// True after the selected item's preview could not start or stopped with
  /// an error; the stage says so in a corner.
  bool get previewFailed => _previewFailed;

  /// The player the stage draws in its media region, or null when the
  /// artwork shows instead (nothing playing yet, failed, a stale item, or
  /// the preview has gone full screen).
  VideoPlayerController? get stagePlayer {
    final player = _player;
    if (_fullScreen ||
        player == null ||
        _playerItemId != _item?.id ||
        !player.value.isInitialized ||
        player.value.hasError) {
      return null;
    }
    return player;
  }

  /// The player to draw full screen, or null while the stage is showing.
  VideoPlayerController? get fullScreenPlayer {
    final player = _player;
    if (!_fullScreen || player == null || !player.value.isInitialized) {
      return null;
    }
    return player;
  }

  /// The item the stage shows. The first call arms the dwell; a later call
  /// with another item (or a changed preference) drops whatever was playing
  /// and arms it again.
  void show(ArrivalItem? item, {required bool previewsEnabled}) {
    final changed =
        _item?.id != item?.id || _previewsEnabled != previewsEnabled;
    _item = item;
    _previewsEnabled = previewsEnabled;
    if (!_shown) {
      _shown = true;
      _schedule();
      return;
    }
    if (changed) {
      _reset();
      _suspended = false;
      _schedule();
    }
  }

  /// Nothing plays while another app is in front; coming back arms the
  /// dwell again.
  void handleLifecycle(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      suspend();
    } else if (_suspended) {
      _suspended = false;
      _schedule();
    }
  }

  /// Leaves the full-screen preview; true when there was one to leave. The
  /// item does not go full screen again until the selection changes.
  bool exitFullScreen() {
    if (!_fullScreen) return false;
    _fullScreen = false;
    _fullScreenDismissed = true;
    notifyListeners();
    return true;
  }

  /// Cancels a counting-down preview and stops a playing one. Used when an
  /// app is being opened over the launcher and when the launcher leaves the
  /// front: a preview starting then would play, with sound, under the app.
  void suspend() {
    _suspended = true;
    _reset();
    if (!_disposed) notifyListeners();
  }

  void _schedule() {
    final uri = _item?.previewVideoUri;
    if (_suspended || !_previewsEnabled || !canPlayPreview(uri)) {
      return;
    }
    _dwellTimer = Timer(dwell, _start);
  }

  Future<void> _start() async {
    final item = _item;
    final uri = item?.previewVideoUri;
    // The binding reports no state until the platform has sent one; only a
    // reported state other than resumed means another app is in front.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (_disposed ||
        _suspended ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed) ||
        item == null ||
        uri == null ||
        !canPlayPreview(uri)) {
      return;
    }
    final player = uri.scheme == 'content'
        ? VideoPlayerController.contentUri(uri)
        : VideoPlayerController.networkUrl(uri);
    _player = player;
    _playerItemId = item.id;
    _previewFailed = false;
    try {
      await player.initialize();
      if (_disposed || _item?.id != item.id || _player != player) {
        await player.dispose();
        return;
      }
      await player.setVolume(1);
      player.addListener(_handlePlayback);
      await player.play();
      if (!_disposed) notifyListeners();
    } on Object {
      if (_player == player) {
        _player = null;
        _playerItemId = null;
        _previewFailed = true;
      }
      await player.dispose();
      if (!_disposed) notifyListeners();
    }
  }

  void _handlePlayback() {
    final player = _player;
    if (_disposed || player == null || _fullScreen) return;
    final value = player.value;
    if (value.hasError) {
      player.removeListener(_handlePlayback);
      _player = null;
      _playerItemId = null;
      _previewFailed = true;
      unawaited(player.dispose());
      notifyListeners();
      return;
    }
    if (value.isInitialized &&
        !_fullScreenDismissed &&
        value.position >= fullScreenAfter &&
        !value.isCompleted) {
      _fullScreen = true;
      notifyListeners();
    }
  }

  void _reset() {
    _dwellTimer?.cancel();
    _dwellTimer = null;
    _fullScreen = false;
    _fullScreenDismissed = false;
    _previewFailed = false;
    final player = _player;
    _player = null;
    _playerItemId = null;
    if (player != null) {
      player.removeListener(_handlePlayback);
      unawaited(player.dispose());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _reset();
    super.dispose();
  }
}
