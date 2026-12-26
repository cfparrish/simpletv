/* Simple TV - GPL-3.0-or-later */

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'ruh_config.dart';
import 'ruh_models.dart';

/// The Ruh calls the television makes, and the transport under them.
///
/// Every call is a POST to `<origin>/rest/v1/rpc/<function>` with the
/// publishable key in the headers, except the next-episode ask, which goes to
/// the `tv-episodes` edge function at `<origin>/functions/v1/tv-episodes`. The transport talks to exactly one host
/// (the configured origin) over https, never follows a redirect, gives up
/// after [ruhRequestTimeout] and refuses a body over [ruhMaxResponseBytes].

const ruhMaxResponseBytes = 4 * 1024 * 1024;
const ruhRequestTimeout = Duration(seconds: 15);

/// Used when a throttled answer or a 429 carries no usable wait.
const ruhDefaultRetryAfter = Duration(seconds: 120);

/// Floors on what the server asks for, so a bad value cannot turn the
/// television into a tight loop (a wait of 0) or into a code that is
/// replaced before anyone can type it.
const ruhMinimumRetryAfter = Duration(seconds: 5);
const ruhMinimumLinkLifetime = Duration(seconds: 30);

Duration atLeast(Duration value, Duration floor) =>
    value < floor ? floor : value;

final RegExp _functionNamePattern = RegExp(r'^[a-z][a-z0-9_]{0,63}$');
final RegExp _edgeFunctionNamePattern = RegExp(r'^[a-z][a-z0-9-]{0,63}$');

sealed class LinkStartResult {
  const LinkStartResult();
}

class LinkCodeIssued extends LinkStartResult {
  const LinkCodeIssued({
    required this.secret,
    required this.userCode,
    required this.expiresIn,
    required this.interval,
  });

  final String secret;
  final String userCode;
  final Duration expiresIn;
  final Duration interval;
}

class LinkThrottled extends LinkStartResult {
  const LinkThrottled(this.retryAfter);

  final Duration retryAfter;
}

sealed class LinkPollResult {
  const LinkPollResult();
}

class LinkPending extends LinkPollResult {
  const LinkPending();
}

class LinkApproved extends LinkPollResult {
  const LinkApproved(this.name);

  final String name;
}

class LinkExpired extends LinkPollResult {
  const LinkExpired();
}

sealed class FeedResult {
  const FeedResult();
}

class FeedUpdated extends FeedResult {
  const FeedUpdated(this.feed);

  final CatalogFeed feed;
}

class FeedUnchanged extends FeedResult {
  const FeedUnchanged(this.version);

  final String version;
}

/// The secret is unknown or the television was disconnected on the phone.
class FeedUnlinked extends FeedResult {
  const FeedUnlinked();
}

class FeedRateLimited extends FeedResult {
  const FeedRateLimited(this.retryAfter);

  final Duration retryAfter;
}

/// A transport or protocol failure. The message is short and generic; it is
/// shown in Diagnostics.
class RuhClientException implements Exception {
  const RuhClientException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The panel's Rate and Lists for one title (tv_title_v1).
sealed class TitleStateResult {
  const TitleStateResult();
}

class TitleStateLoaded extends TitleStateResult {
  const TitleStateLoaded(this.state);

  final RuhTitleState state;
}

/// A trending title Ruh does not have yet.
class TitleNotOnRuh extends TitleStateResult {
  const TitleNotOnRuh();
}

/// Unlinked, over the budget, or an answer the TV cannot use.
class TitleStateUnavailable extends TitleStateResult {
  const TitleStateUnavailable();
}

/// A rating or a list change (tv_rate_v1, tv_list_set_v1).
sealed class TitleWriteResult {
  const TitleWriteResult();
}

class TitleWriteSaved extends TitleWriteResult {
  const TitleWriteSaved();
}

/// The server said no: the reason is its status ('removed' for a rating
/// moderation took down, 'no_list', 'not_on_ruh', 'unlinked', 'limited').
class TitleWriteRefused extends TitleWriteResult {
  const TitleWriteRefused(this.reason);

  final String reason;
}

sealed class SeasonResult {
  const SeasonResult();
}

/// The season's episodes and their days.
class SeasonAnswered extends SeasonResult {
  const SeasonAnswered(this.season);

  final RuhSeason season;
}

/// Ruh found no show for certain, or the TV is no longer linked.
class SeasonUnknown extends SeasonResult {
  const SeasonUnknown();
}

/// No answer this time (no network, a limit, a server error).
class SeasonUnavailable extends SeasonResult {
  const SeasonUnavailable();
}

abstract interface class RuhClient {
  Future<LinkStartResult> startLink();

  Future<LinkPollResult> pollLink(String secret);

  Future<FeedResult> fetchFeed(String secret, {String? knownVersion});

  /// The account's score and lists for one title. [titleId] is the feed's
  /// entry id: a Ruh entry id, or tmdb-movie-N / tmdb-tv-N for trending.
  Future<TitleStateResult> fetchTitleState(String secret, String titleId);

  Future<TitleWriteResult> rateTitle(String secret, String titleId, int score);

  Future<TitleWriteResult> setTitleList(
    String secret,
    String titleId,
    String listId, {
    required bool inList,
  });

  /// The dates of one season of a show, for a show its app dropped: [title]
  /// is the app's name for it, [entryId] the Ruh show the TV matched it to
  /// (when it did), and [season], [episode] and [episodeTitle] the episode
  /// the viewer was on.
  Future<SeasonResult> fetchSeason(
    String secret, {
    required String title,
    String? entryId,
    required int season,
    required int episode,
    String? episodeTitle,
  });
}

/// One RPC answer as the transport hands it over: status, the Retry-After
/// header when present, and the body as text.
@immutable
class RuhRpcResponse {
  const RuhRpcResponse({
    required this.statusCode,
    required this.body,
    this.retryAfter,
  });

  final int statusCode;
  final String body;
  final Duration? retryAfter;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

abstract interface class RuhTransport {
  Future<RuhRpcResponse> post(String function, Map<String, Object?> body);

  /// A POST to one of Ruh's edge functions instead of an RPC.
  Future<RuhRpcResponse> postFunction(
    String function,
    Map<String, Object?> body,
  );
}

/// Maps the RPC answers onto results. Pure apart from the transport, so tests
/// drive it with canned responses.
class RuhRpcClient implements RuhClient {
  const RuhRpcClient(this.transport);

  final RuhTransport transport;

  @override
  Future<LinkStartResult> startLink() async {
    final response = await transport.post('tv_link_start', const {});
    if (response.statusCode == HttpStatus.tooManyRequests) {
      return LinkThrottled(_retryAfter(response.retryAfter));
    }
    final json = _object(response);
    switch (_string(json['status'])) {
      case 'pending':
        final secret = _string(json['secret']);
        final userCode = _string(json['user_code']);
        if (secret == null || userCode == null) {
          throw const RuhClientException('Incomplete link answer');
        }
        return LinkCodeIssued(
          secret: secret,
          userCode: userCode,
          expiresIn: atLeast(
            _seconds(json['expires_in']) ?? const Duration(minutes: 10),
            ruhMinimumLinkLifetime,
          ),
          interval: _seconds(json['interval']) ?? const Duration(seconds: 5),
        );
      case 'throttled':
        return LinkThrottled(_retryAfter(_seconds(json['retry_after'])));
      default:
        throw const RuhClientException('Unexpected link answer');
    }
  }

  @override
  Future<LinkPollResult> pollLink(String secret) async {
    final response = await transport.post('tv_link_poll', {'p_secret': secret});
    // A throttled poll is simply tried again on the next tick.
    if (response.statusCode == HttpStatus.tooManyRequests) {
      return const LinkPending();
    }
    final json = _object(response);
    return switch (_string(json['status'])) {
      'pending' => const LinkPending(),
      'approved' => LinkApproved(_string(json['name']) ?? 'TV'),
      'expired' => const LinkExpired(),
      _ => throw const RuhClientException('Unexpected link answer'),
    };
  }

  @override
  Future<FeedResult> fetchFeed(String secret, {String? knownVersion}) async {
    final response = await transport.post('tv_feed_v1', {
      'p_secret': secret,
      'p_known_version': knownVersion,
    });
    if (response.statusCode == HttpStatus.tooManyRequests) {
      return FeedRateLimited(_retryAfter(response.retryAfter));
    }
    final json = _object(response);
    if (json['unchanged'] == true) {
      return FeedUnchanged(_string(json['version']) ?? knownVersion ?? '');
    }
    if (_string(json['status']) == 'unlinked') return const FeedUnlinked();
    final feed = CatalogFeed.fromJson(json);
    if (feed == null) throw const RuhClientException('Unexpected feed answer');
    return FeedUpdated(feed);
  }

  @override
  Future<TitleStateResult> fetchTitleState(
      String secret, String titleId) async {
    final response = await transport.post('tv_title_v1', {
      'p_secret': secret,
      'p_title': titleId,
    });
    if (response.statusCode == HttpStatus.tooManyRequests) {
      return const TitleStateUnavailable();
    }
    final json = _object(response);
    switch (_string(json['status'])) {
      case 'ok':
        final state = RuhTitleState.fromJson(json);
        return state == null
            ? const TitleStateUnavailable()
            : TitleStateLoaded(state);
      case 'not_on_ruh':
        return const TitleNotOnRuh();
      default:
        return const TitleStateUnavailable();
    }
  }

  @override
  Future<TitleWriteResult> rateTitle(
          String secret, String titleId, int score) async =>
      _write(await transport.post('tv_rate_v1', {
        'p_secret': secret,
        'p_title': titleId,
        'p_score': score,
      }));

  @override
  Future<TitleWriteResult> setTitleList(
    String secret,
    String titleId,
    String listId, {
    required bool inList,
  }) async =>
      _write(await transport.post('tv_list_set_v1', {
        'p_secret': secret,
        'p_title': titleId,
        'p_list_id': listId,
        'p_in': inList,
      }));

  @override
  Future<SeasonResult> fetchSeason(
    String secret, {
    required String title,
    String? entryId,
    required int season,
    required int episode,
    String? episodeTitle,
  }) async {
    final response = await transport.postFunction('tv-episodes', {
      'secret': secret,
      'title': title,
      if (entryId != null) 'entry_id': entryId,
      'season': season,
      'episode': episode,
      if (episodeTitle != null) 'episode_title': episodeTitle,
    });
    if (!response.isSuccess) return const SeasonUnavailable();
    final json = _object(response);
    switch (_string(json['status'])) {
      case 'ok':
        final answer = RuhSeason.fromJson(json);
        return answer == null || answer.season != season
            ? const SeasonUnavailable()
            : SeasonAnswered(answer);
      case 'unknown' || 'unlinked':
        return const SeasonUnknown();
      default:
        return const SeasonUnavailable();
    }
  }

  static TitleWriteResult _write(RuhRpcResponse response) {
    if (response.statusCode == HttpStatus.tooManyRequests) {
      return const TitleWriteRefused('limited');
    }
    final json = _object(response);
    final status = _string(json['status']);
    return status == 'ok'
        ? const TitleWriteSaved()
        : TitleWriteRefused(status ?? 'unknown');
  }

  static Duration _retryAfter(Duration? requested) =>
      atLeast(requested ?? ruhDefaultRetryAfter, ruhMinimumRetryAfter);

  static Map<String, Object?> _object(RuhRpcResponse response) {
    if (!response.isSuccess) {
      throw RuhClientException('Server answered ${response.statusCode}');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const RuhClientException('Unreadable answer');
    }
    if (decoded is! Map) throw const RuhClientException('Unexpected answer');
    return decoded.map((key, value) => MapEntry(key.toString(), value));
  }

  static String? _string(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static Duration? _seconds(Object? value) {
    final seconds = switch (value) {
      final int number => number,
      final num number when number.isFinite => number.round(),
      final String text => int.tryParse(text.trim()),
      _ => null,
    };
    return seconds == null || seconds < 0 ? null : Duration(seconds: seconds);
  }
}

/// Reads a body while refusing to hold more than [maxBytes] of it.
Future<Uint8List> readBoundedBody(
  Stream<List<int>> body, {
  int maxBytes = ruhMaxResponseBytes,
}) async {
  final builder = BytesBuilder(copy: false);
  var total = 0;
  await for (final chunk in body) {
    total += chunk.length;
    if (total > maxBytes) throw const RuhClientException('Answer too large');
    builder.add(chunk);
  }
  return builder.takeBytes();
}

/// Parses a Retry-After header given in seconds. HTTP dates are not expected
/// from the feed and fall back to the caller's default.
Duration? parseRetryAfter(String? header) {
  if (header == null) return null;
  final seconds = int.tryParse(header.trim());
  if (seconds == null || seconds < 0) return null;
  return Duration(seconds: seconds);
}

/// `dart:io` transport bound to the configured origin.
class HttpRuhTransport implements RuhTransport {
  HttpRuhTransport(this.config) : _origin = config.origin! {
    assert(config.isConfigured, 'Ruh transport needs a configured origin');
  }

  final RuhConfig config;
  final Uri _origin;

  @override
  Future<RuhRpcResponse> post(
    String function,
    Map<String, Object?> body,
  ) {
    if (!_functionNamePattern.hasMatch(function)) {
      throw ArgumentError.value(function, 'function');
    }
    return _send('/rest/v1/rpc/$function', body);
  }

  @override
  Future<RuhRpcResponse> postFunction(
    String function,
    Map<String, Object?> body,
  ) {
    if (!_edgeFunctionNamePattern.hasMatch(function)) {
      throw ArgumentError.value(function, 'function');
    }
    return _send('/functions/v1/$function', body);
  }

  Future<RuhRpcResponse> _send(String path, Map<String, Object?> body) async {
    final uri = _origin.replace(path: path, query: null, fragment: null);
    final client = HttpClient()
      ..connectionTimeout = ruhRequestTimeout
      ..autoUncompress = true;
    try {
      final request = await client.postUrl(uri).timeout(ruhRequestTimeout);
      request
        ..followRedirects = false
        ..maxRedirects = 0
        ..persistentConnection = false;
      final payload = utf8.encode(jsonEncode(body));
      request.headers
        ..set(HttpHeaders.contentTypeHeader, 'application/json')
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set('apikey', config.anonKey)
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${config.anonKey}')
        ..set(HttpHeaders.userAgentHeader, 'SimpleTV/0.1 AndroidTV');
      request.contentLength = payload.length;
      request.add(payload);
      final response = await request.close().timeout(ruhRequestTimeout);
      if (response.isRedirect ||
          (response.statusCode >= 300 && response.statusCode < 400)) {
        throw const RuhClientException('Redirect refused');
      }
      if (response.contentLength > ruhMaxResponseBytes) {
        throw const RuhClientException('Answer too large');
      }
      final bytes = await readBoundedBody(response).timeout(ruhRequestTimeout);
      return RuhRpcResponse(
        statusCode: response.statusCode,
        body: utf8.decode(bytes, allowMalformed: true),
        retryAfter: parseRetryAfter(
          response.headers.value(HttpHeaders.retryAfterHeader),
        ),
      );
    } on TimeoutException {
      throw const RuhClientException('Timed out');
    } on HandshakeException {
      throw const RuhClientException('Secure connection failed');
    } on SocketException {
      throw const RuhClientException('No connection');
    } on HttpException {
      throw const RuhClientException('Connection failed');
    } finally {
      client.close(force: true);
    }
  }
}
