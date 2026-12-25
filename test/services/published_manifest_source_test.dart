import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/services/published_manifest_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_http_client.dart';

final _base = Uri.parse('https://pages.test/data/');
final _manifestUri = _base.resolve('manifest.json');

String _manifest(String fingerprint) => jsonEncode({
      'formatVersion': PublishedData.manifestFormatVersion,
      'generatedAt': '2026-10-15T00:00:00.000Z',
      'fingerprint': fingerprint,
      'regions': <String, Object?>{},
    });

void main() {
  late FakeHttpClient http;
  late PublishedManifestSource source;

  setUp(() {
    http = FakeHttpClient();
    source = PublishedManifestSource(httpClient: http, baseUri: _base);
  });

  test('reads the default site unless told otherwise', () {
    expect(
      PublishedManifestSource(httpClient: http).baseUri,
      PublishedData.baseUri,
    );
    expect(source.baseUri, _base);
  });

  test('makes no request until asked', () {
    expect(http.requestedUris, isEmpty);
  });

  test('fetch downloads the manifest every time', () async {
    http.registerText(_manifestUri, _manifest('one'));
    expect((await source.fetch()).fingerprint, 'one');

    http.registerText(_manifestUri, _manifest('two'));
    expect((await source.fetch()).fingerprint, 'two');

    expect(http.requestedUris, [_manifestUri, _manifestUri]);
  });

  test('current serves the fetched manifest without a request', () async {
    http.registerText(_manifestUri, _manifest('one'));
    await source.fetch();
    http.registerText(_manifestUri, _manifest('two'));
    http.requestedUris.clear();

    expect((await source.current()).fingerprint, 'one');
    expect((await source.current()).fingerprint, 'one');
    expect(http.requestedUris, isEmpty);

    // The next fetch is what current then serves.
    await source.fetch();
    expect((await source.current()).fingerprint, 'two');
  });

  test('current downloads once when nothing was fetched yet', () async {
    http.registerText(_manifestUri, _manifest('one'));

    final manifests = await Future.wait([
      source.current(),
      source.current(),
      source.current(),
    ]);

    expect(manifests.map((manifest) => manifest.fingerprint).toSet(), {'one'});
    expect(http.requestedUris, [_manifestUri]);
    await source.current();
    expect(http.requestedUris, [_manifestUri]);
  });

  test('a failed fetch throws and keeps the last good manifest', () async {
    http.registerText(_manifestUri, _manifest('one'));
    await source.fetch();
    http.registerText(_manifestUri, 'not json');

    await expectLater(source.fetch(), throwsFormatException);

    expect((await source.current()).fingerprint, 'one');
  });

  test('throws the errors of the download and of the parser as they are',
      () async {
    // The snapshot sync shows these and falls back on them.
    await expectLater(
      source.fetch(),
      throwsA(
        isA<NetworkFailure>().having((e) => e.statusCode, 'statusCode', 404),
      ),
    );

    http.registerText(_manifestUri, '{"formatVersion": 99}');
    await expectLater(source.fetch(), throwsA(isA<ParseFailure>()));
  });

  test('current tries again after a failed download', () async {
    await expectLater(source.current(), throwsA(isA<NetworkFailure>()));

    http.registerText(_manifestUri, _manifest('one'));

    expect((await source.current()).fingerprint, 'one');
    expect(http.requestedUris, [_manifestUri, _manifestUri]);
  });

  test('of two overlapping fetches the later one is remembered', () async {
    final gated = _GatedHttpClient();
    final source = PublishedManifestSource(httpClient: gated, baseUri: _base);

    final first = source.fetch();
    final second = source.fetch();
    // The later request is answered first.
    gated.answers[1].complete(_manifest('second'));
    expect((await second).fingerprint, 'second');
    gated.answers[0].complete(_manifest('first'));
    expect((await first).fingerprint, 'first');

    expect((await source.current()).fingerprint, 'second');
  });

  test('resolves the manifest against a base without a trailing slash',
      () async {
    http.registerText(_manifestUri, _manifest('one'));
    final source = PublishedManifestSource(
      httpClient: http,
      baseUri: Uri.parse('https://pages.test/data'),
    );

    expect((await source.fetch()).fingerprint, 'one');
  });
}

/// Answers each text request when the test completes its [answers] entry.
class _GatedHttpClient implements NexusHttpClient {
  final answers = <Completer<String>>[];

  @override
  Future<String> getText(Uri uri) {
    final answer = Completer<String>();
    answers.add(answer);
    return answer.future;
  }

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) =>
      throw UnimplementedError();

  @override
  Future<Uint8List> getBytes(Uri uri) => throw UnimplementedError();
}
