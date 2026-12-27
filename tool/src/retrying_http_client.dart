import 'dart:async';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';

/// Downloads for an unattended build. A connection that hangs would hold the
/// build, and with it every later one, until the runner gives up hours
/// later, and one lost table costs a region its update: every try has a
/// time limit, and what another try can cure is tried again.
class RetryingHttpClient implements NexusHttpClient {
  RetryingHttpClient(
    this._inner, {
    this.tryTimeout = const Duration(seconds: 60),
    this.delays = const [Duration(seconds: 2), Duration(seconds: 10)],
  });

  final NexusHttpClient _inner;

  /// For the answer and its body together.
  final Duration tryTimeout;

  /// The waits between the tries: one more try than there are waits.
  final List<Duration> delays;

  @override
  Future<String> getText(Uri uri) => _retry(uri, _inner.getText);

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) =>
      _retry(uri, _inner.getTextWithRevision);

  @override
  Future<Uint8List> getBytes(Uri uri) => _retry(uri, _inner.getBytes);

  Future<T> _retry<T>(Uri uri, Future<T> Function(Uri uri) get) async {
    for (var tries = 0;; tries++) {
      try {
        return await get(uri).timeout(
          tryTimeout,
          onTimeout: () => throw NetworkFailure(
            'GET $uri took longer than ${tryTimeout.inSeconds} s',
          ),
        );
      } on NetworkFailure catch (failure) {
        if (tries >= delays.length || !_mayPass(failure.statusCode)) {
          rethrow;
        }
        await Future<void>.delayed(delays[tries]);
      }
    }
  }

  /// No answer, a busy server or a failed one; a 404 stays one.
  static bool _mayPass(int? status) =>
      status == null || status == 429 || status >= 500;
}
