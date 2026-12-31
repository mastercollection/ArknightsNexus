import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../errors/app_failure.dart';
import 'http_client.dart';

class PackageHttpClient implements NexusHttpClient {
  PackageHttpClient({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  /// Same user agent as the Tauri backend's reqwest client. Browsers send
  /// their own and would turn the header into a CORS preflight, so the web
  /// build (the same check as Flutter's `kIsWeb`) sends none.
  static const _headers = bool.fromEnvironment('dart.library.js_util')
      ? <String, String>{}
      : {'user-agent': 'ArknightsNexus/0.1.0'};

  final http.Client _client;
  final bool _ownsClient;

  @override
  Future<String> getText(Uri uri) async {
    final response = await _get(uri);
    return _text(response);
  }

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) async {
    final response = await _get(uri);
    return HttpTextResponse(
      _text(response),
      revision: response.headers['etag'] ?? response.headers['last-modified'],
    );
  }

  @override
  Future<Uint8List> getBytes(Uri uri) async {
    final response = await _get(uri);
    return response.bodyBytes;
  }

  /// Every text source is UTF-8, but not every response says so: GitHub serves
  /// uniequip_table.json as `application/octet-stream`, which
  /// [http.Response.body] would decode as Latin-1.
  static String _text(http.Response response) =>
      utf8.decode(response.bodyBytes);

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  Future<http.Response> _get(Uri uri) async {
    try {
      final response = await _client.get(uri, headers: _headers);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw NetworkFailure(
          'GET $uri failed with HTTP ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }

      return response;
    } on AppFailure {
      rethrow;
    } catch (error) {
      throw NetworkFailure('GET $uri failed: $error');
    }
  }
}
