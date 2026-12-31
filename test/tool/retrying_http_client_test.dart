import 'dart:async';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/retrying_http_client.dart';

void main() {
  final uri = Uri.parse('https://example.com/table.json');

  RetryingHttpClient client(_Answers answers) => RetryingHttpClient(
        answers,
        tryTimeout: const Duration(milliseconds: 20),
        delays: const [Duration.zero, Duration.zero],
      );

  test('tries again after a busy server and a lost connection', () async {
    final answers = _Answers([
      () async => throw const NetworkFailure('busy', statusCode: 503),
      () async => throw const NetworkFailure('reset'),
      () async => 'table',
    ]);
    expect(await client(answers).getText(uri), 'table');
    expect(answers.asked, 3);
  });

  test('gives a connection that hangs another try', () async {
    final answers = _Answers([
      () => Completer<String>().future,
      () async => 'table',
    ]);
    expect(await client(answers).getText(uri), 'table');
    expect(answers.asked, 2);
  });

  test('gives up after the last try and at once on a missing file', () async {
    final down = _Answers([
      for (var i = 0; i < 5; i++)
        () async => throw const NetworkFailure('down', statusCode: 500),
    ]);
    await expectLater(
      client(down).getText(uri),
      throwsA(isA<NetworkFailure>()),
    );
    expect(down.asked, 3);

    final missing = _Answers([
      () async => throw const NetworkFailure('missing', statusCode: 404),
      () async => 'table',
    ]);
    await expectLater(
      client(missing).getText(uri),
      throwsA(
        isA<NetworkFailure>().having((e) => e.statusCode, 'status', 404),
      ),
    );
    expect(missing.asked, 1);
  });
}

class _Answers implements NexusHttpClient {
  _Answers(this._answers);

  final List<Future<String> Function()> _answers;
  int asked = 0;

  @override
  Future<String> getText(Uri uri) => _answers[asked++]();

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) async =>
      HttpTextResponse(await getText(uri));

  @override
  Future<Uint8List> getBytes(Uri uri) async => Uint8List(0);
}
