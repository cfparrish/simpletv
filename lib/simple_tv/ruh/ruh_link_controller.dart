/* Simple TV - GPL-3.0-or-later */

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ruh_client.dart';

/// The state machine behind the link screen.
///
/// start -> a code is shown -> poll every `interval` -> approved: the secret
/// and the name are handed to [onApproved]. A code that expires (the server
/// says so, or its lifetime has passed) is replaced with a new one. A
/// throttled start waits `retry_after` and starts again. While the launcher
/// is not in front ([suspend]) nothing is polled or minted; [resume] picks
/// the flow up where it stopped.
enum RuhLinkPhase {
  /// Asking the server for a code.
  requesting,

  /// A code is on screen and the phone has not approved it yet.
  waitingForApproval,

  /// The phone approved the code and the secret is stored.
  approved,

  /// The server refused to issue a code for now; a retry is scheduled.
  throttled,

  /// Could not get a code or store the secret; the viewer can try again.
  failed,
}

class RuhLinkController extends ChangeNotifier {
  RuhLinkController({
    required this.client,
    required this.onApproved,
  });

  final RuhClient client;

  /// Stores the secret under the name the phone gave the television.
  final Future<void> Function(String secret, String name) onApproved;

  RuhLinkPhase phase = RuhLinkPhase.requesting;

  /// The code to enter on the phone, formatted `XXXX-XXXX`.
  String? userCode;

  /// The television's name once approved.
  String? tvName;

  /// How long the server asked to wait while [phase] is throttled.
  Duration retryAfter = Duration.zero;

  /// True after a poll failed to reach the server; polling continues.
  bool unreachable = false;

  /// How long the code on screen has left, by the polls counted so far.
  Duration get remaining {
    final left = _expiresIn - _elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  String? _secret;
  Duration _interval = const Duration(seconds: 5);
  Duration _expiresIn = const Duration(minutes: 10);
  Duration _elapsed = Duration.zero;
  Timer? _timer;
  var _suspended = false;
  // Set when a start was due while suspended; resume runs it.
  var _startOnResume = false;
  var _disposed = false;
  var _generation = 0;

  Future<void> start() async {
    if (_suspended) {
      _startOnResume = true;
      return;
    }
    final generation = ++_generation;
    _timer?.cancel();
    _secret = null;
    userCode = null;
    unreachable = false;
    _elapsed = Duration.zero;
    phase = RuhLinkPhase.requesting;
    notifyListeners();
    try {
      final result = await client.startLink();
      if (_disposed || generation != _generation) return;
      switch (result) {
        case LinkCodeIssued(
            :final secret,
            :final userCode,
            :final expiresIn,
            :final interval
          ):
          _secret = secret;
          this.userCode = formatUserCode(userCode);
          _interval = atLeast(interval, const Duration(seconds: 1));
          _expiresIn = atLeast(expiresIn, ruhMinimumLinkLifetime);
          phase = RuhLinkPhase.waitingForApproval;
          _armPoll();
        case LinkThrottled(:final retryAfter):
          this.retryAfter = atLeast(retryAfter, ruhMinimumRetryAfter);
          phase = RuhLinkPhase.throttled;
          _timer = Timer(this.retryAfter, () => unawaited(start()));
      }
    } on Object {
      if (_disposed || generation != _generation) return;
      phase = RuhLinkPhase.failed;
    }
    notifyListeners();
  }

  void _armPoll() {
    _timer?.cancel();
    if (_suspended) return;
    _timer = Timer(_interval, _poll);
  }

  Future<void> _poll() async {
    final secret = _secret;
    final generation = _generation;
    if (_disposed ||
        _suspended ||
        secret == null ||
        phase != RuhLinkPhase.waitingForApproval) {
      return;
    }
    _elapsed += _interval;
    try {
      final result = await client.pollLink(secret);
      if (_disposed || generation != _generation) return;
      switch (result) {
        case LinkApproved(:final name):
          _secret = null;
          tvName = name;
          try {
            await onApproved(secret, name);
            if (_disposed) return;
            phase = RuhLinkPhase.approved;
          } on Object {
            if (_disposed) return;
            phase = RuhLinkPhase.failed;
          }
          notifyListeners();
          return;
        case LinkExpired():
          unawaited(start());
          return;
        case LinkPending():
          unreachable = false;
      }
    } on Object {
      if (_disposed || generation != _generation) return;
      unreachable = true;
    }
    if (_elapsed >= _expiresIn) {
      // The code's lifetime is over whatever the last poll said.
      unawaited(start());
      return;
    }
    notifyListeners();
    _armPoll();
  }

  /// Polls at once instead of waiting for the next tick.
  @visibleForTesting
  Future<void> pollNow() {
    _timer?.cancel();
    return _poll();
  }

  /// Parks the flow while the launcher is not in front: no poll, no new
  /// code. The code on screen keeps its server-side lifetime.
  void suspend() {
    if (_suspended) return;
    _suspended = true;
    if (phase == RuhLinkPhase.throttled && _timer?.isActive == true) {
      // The wait may run out while suspended; the start it owed happens on
      // resume rather than in the background.
      _startOnResume = true;
    }
    _timer?.cancel();
    _timer = null;
  }

  /// Continues after [suspend]: polls at once when a code is waiting,
  /// starts again when a start was due.
  void resume() {
    if (!_suspended) return;
    _suspended = false;
    if (_startOnResume) {
      _startOnResume = false;
      unawaited(start());
      return;
    }
    if (phase == RuhLinkPhase.waitingForApproval && _secret != null) {
      unawaited(_poll());
    }
  }

  /// Stops polling. A code already shown simply expires on the server.
  void cancel() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _secret = null;
    _startOnResume = false;
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
    super.dispose();
  }

  /// `ABCDEFGH` -> `ABCD-EFGH`; anything else is shown as sent.
  static String formatUserCode(String raw) {
    final compact = raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (compact.length != 8) return raw.trim();
    return '${compact.substring(0, 4)}-${compact.substring(4)}';
  }
}
