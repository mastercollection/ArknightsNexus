import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';

/// Answers with the text registered for a URI, 404 for any other, or as
/// [failure] says; [gate] holds the answers back.
class FakeStoryHttp implements NexusHttpClient {
  final texts = <Uri, String>{};
  final requests = <Uri>[];
  NetworkFailure? failure;
  Completer<void>? gate;
  int running = 0;
  int mostRunning = 0;

  void script(String path, String text, {RegionCode region = RegionCode.kr}) =>
      texts[region.descriptor.storyUri(path)] = text;

  @override
  Future<Uint8List> getBytes(Uri uri) async {
    requests.add(uri);
    running++;
    mostRunning = running > mostRunning ? running : mostRunning;
    try {
      await gate?.future;
      if (failure case final failure?) {
        throw failure;
      }
      final text = texts[uri];
      if (text == null) {
        throw const NetworkFailure('404', statusCode: 404);
      }
      return utf8.encode(text);
    } finally {
      running--;
    }
  }

  @override
  Future<String> getText(Uri uri) => throw UnimplementedError();

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) =>
      throw UnimplementedError();
}
