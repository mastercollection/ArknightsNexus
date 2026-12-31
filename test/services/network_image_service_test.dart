import 'dart:typed_data';

import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/services/network_image_service.dart';
import 'package:arknight_nexus/widgets/resolved_image_provider.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_http_client.dart';

void main() {
  group('NetworkImageService', () {
    late FakeHttpClient http;
    late NetworkImageService service;

    setUp(() {
      http = FakeHttpClient();
      service = NetworkImageService(httpClient: http);
    });

    test('downloads once and keeps the bytes for the session', () async {
      final url = Uri.parse('$imageRemoteBaseUrl/items/30012.png');
      http.registerBytes(url, [1, 2, 3]);
      const request = ImageRequest(kind: CachedImageKind.itemIcon, id: '30012');

      final results = await Future.wait([
        service.resolve(request),
        service.resolve(request),
      ]);
      final again = await service.resolve(request);

      expect(results.first.isReady, isTrue);
      expect(results.first.bytes, [1, 2, 3]);
      expect(results.first.filePath, isNull);
      expect(identical(again, results.first), isTrue);
      expect(http.requestedUris, [url]);
    });

    test('tries the next candidate URL', () async {
      final upper = Uri.parse('$imageRemoteBaseUrl/equipt/SPC-X.png');
      http.registerBytes(upper, [9]);

      final result = await service.resolve(
        const ImageRequest(kind: CachedImageKind.moduleType, id: 'spc-x'),
      );

      expect(result.bytes, [9]);
      expect(http.requestedUris, [
        Uri.parse('$imageRemoteBaseUrl/equipt/spc-x.png'),
        upper,
      ]);
    });

    test('asks for a + in an id as %2B', () async {
      final url = Uri.parse(
        '$imageRemoteBaseUrl/avatar/ASSISTANT/char_002_amiya_1%2B.png',
      );
      http.registerBytes(url, [4]);

      final result = await service.resolve(
        const ImageRequest(
          kind: CachedImageKind.portrait,
          id: 'char_002_amiya_1+',
        ),
      );

      expect(result.bytes, [4]);
      expect('${http.requestedUris.single}', endsWith('amiya_1%2B.png'));
    });

    test('reports a missing image and retries it next time', () async {
      const request = ImageRequest(kind: CachedImageKind.portrait, id: 'none');

      expect((await service.resolve(request)).isReady, isFalse);
      await service.resolve(request);

      expect(http.requestedUris, hasLength(2));
    });

    test('rejects unsafe ids without a request', () async {
      final result = await service.resolve(
        const ImageRequest(kind: CachedImageKind.portrait, id: '../x'),
      );

      expect(result.isReady, isFalse);
      expect(http.requestedUris, isEmpty);
    });
  });

  group('NetworkImageService memory bound', () {
    late FakeHttpClient http;
    late NetworkImageService service;

    Uri urlOf(String id) => Uri.parse('$imageRemoteBaseUrl/mapreview/$id.png');
    ImageRequest preview(String id) =>
        ImageRequest(kind: CachedImageKind.mapPreview, id: id);
    int downloadsOf(String id) =>
        http.requestedUris.where((uri) => uri == urlOf(id)).length;

    setUp(() {
      http = FakeHttpClient();
      // Room for two of the four-byte images below, not three.
      service = NetworkImageService(httpClient: http, maxResolvedBytes: 10);
      for (final id in ['a', 'b', 'c', 'd']) {
        http.registerBytes(urlOf(id), [1, 2, 3, 4]);
      }
    });

    test('keeps about 32 MiB by default', () {
      expect(
        NetworkImageService(httpClient: http).maxResolvedBytes,
        32 * 1024 * 1024,
      );
    });

    test('drops the least recently used image over the limit', () async {
      await service.resolve(preview('a'));
      await service.resolve(preview('b'));
      await service.resolve(preview('c'));

      // b and c are still held; a went and is downloaded again.
      await service.resolve(preview('b'));
      await service.resolve(preview('c'));
      expect(http.requestedUris, hasLength(3));
      final again = await service.resolve(preview('a'));

      expect(again.bytes, [1, 2, 3, 4]);
      expect(downloadsOf('a'), 2);
      expect(downloadsOf('b'), 1);
      expect(downloadsOf('c'), 1);
    });

    test('an image that was used again outlives an older one', () async {
      await service.resolve(preview('a'));
      await service.resolve(preview('b'));
      await service.resolve(preview('a'));
      await service.resolve(preview('c'));

      await service.resolve(preview('a'));
      expect(downloadsOf('a'), 1);
      await service.resolve(preview('b'));
      expect(downloadsOf('b'), 2);
    });

    test('never drops a download that is under way', () async {
      await service.resolve(preview('a'));
      await service.resolve(preview('b'));
      // c and d start together: each finishes over the limit while the
      // other may still be loading.
      final both = await Future.wait([
        service.resolve(preview('c')),
        service.resolve(preview('d')),
      ]);

      expect(both.every((image) => image.isReady), isTrue);
      expect(downloadsOf('c'), 1);
      expect(downloadsOf('d'), 1);
      await service.resolve(preview('c'));
      await service.resolve(preview('d'));
      expect(downloadsOf('c'), 1);
      expect(downloadsOf('d'), 1);
    });

    test('keeps an image larger than the whole limit until the next one',
        () async {
      http.registerBytes(urlOf('big'), List.filled(64, 7));

      final first = await service.resolve(preview('big'));
      final second = await service.resolve(preview('big'));

      expect(identical(first, second), isTrue);
      expect(downloadsOf('big'), 1);
      await service.resolve(preview('a'));
      await service.resolve(preview('big'));
      expect(downloadsOf('big'), 2);
    });

    test('a forced refresh replaces the held bytes', () async {
      await service.resolve(preview('a'));
      await service.resolve(preview('b'));
      http.registerBytes(urlOf('a'), [9, 9, 9, 9]);

      final refreshed = await service.resolve(
        const ImageRequest(
          kind: CachedImageKind.mapPreview,
          id: 'a',
          forceRefresh: true,
        ),
      );

      expect(refreshed.bytes, [9, 9, 9, 9]);
      // Still two images of four bytes: nothing had to go.
      await service.resolve(preview('a'));
      await service.resolve(preview('b'));
      expect(downloadsOf('a'), 2);
      expect(downloadsOf('b'), 1);
    });
  });

  group('resolvedImageProvider', () {
    test('bytes become a MemoryImage', () {
      final bytes = Uint8List.fromList([1]);
      final provider = resolvedImageProvider(ResolvedImage.bytes(bytes));

      expect(provider, isA<MemoryImage>());
      expect((provider! as MemoryImage).bytes, same(bytes));
    });

    test('a cached file becomes a FileImage on native builds', () {
      final provider = resolvedImageProvider(
        const ResolvedImage.file('/cache/images/items/30012.png'),
      );

      expect(provider, isA<FileImage>());
      expect(
        (provider! as FileImage).file.path,
        '/cache/images/items/30012.png',
      );
    });

    test('a missing image has no provider', () {
      expect(resolvedImageProvider(const ResolvedImage.missing()), isNull);
    });
  });
}
