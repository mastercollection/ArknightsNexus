import 'dart:io';

import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/repositories/file_image_cache_repository.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_directories.dart';
import '../support/fake_http_client.dart';

void main() {
  group('DartImageCacheService', () {
    late Directory tempRoot;
    late FakeAppDirectories directories;
    late FakeHttpClient httpClient;
    late FileImageCacheRepository repository;
    late DartImageCacheService service;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('nexus-image-test-');
      directories = FakeAppDirectories(tempRoot);
      httpClient = FakeHttpClient();
      repository = FileImageCacheRepository(directories);
      service = DartImageCacheService(
        httpClient: httpClient,
        repository: repository,
      );
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('downloads, caches, and returns a ready file', () async {
      const id = 'char_002_amiya';
      final url = Uri.parse(
        '$imageRemoteBaseUrl/avatar/ASSISTANT/$id.png',
      );
      httpClient.registerBytes(url, [1, 2, 3, 4]);

      final result = await service.resolve(
        const ImageRequest(kind: CachedImageKind.portrait, id: id),
      );

      expect(result.isReady, isTrue);
      expect(await File(result.filePath!).readAsBytes(), [1, 2, 3, 4]);
      expect(result.filePath!, endsWith('char_002_amiya.png'));

      // No stale .part file remains.
      final part = File(
        await repository.pathFor('images/portraits/$id.png.part'),
      );
      expect(await part.exists(), isFalse);
    });

    test('serves a second request from disk without re-downloading', () async {
      const id = 'sugar';
      final url = Uri.parse('$imageRemoteBaseUrl/items/$id.png');
      httpClient.registerBytes(url, [9]);

      await service.resolve(
        const ImageRequest(kind: CachedImageKind.itemIcon, id: id),
      );

      // Fresh service instance shares the cache directory but not memory cache.
      final coldService = DartImageCacheService(
        httpClient: FakeHttpClient(),
        repository: repository,
      );
      final result = await coldService.resolve(
        const ImageRequest(kind: CachedImageKind.itemIcon, id: id),
      );

      expect(result.isReady, isTrue);
    });

    test('shares one download between concurrent requests', () async {
      const id = 'enemy_1007_slime_2';
      final url = Uri.parse('$imageRemoteBaseUrl/enemy/$id.png');
      httpClient.registerBytes(url, [5, 5]);
      const request = ImageRequest(kind: CachedImageKind.enemyIcon, id: id);

      final results = await Future.wait([
        service.resolve(request),
        service.resolve(request),
        service.resolve(request),
      ]);

      expect(results.every((result) => result.isReady), isTrue);
      expect(httpClient.requestedUris.where((uri) => uri == url), hasLength(1));
      expect(await File(results.first.filePath!).readAsBytes(), [5, 5]);
    });

    test('falls back to the next candidate url on failure', () async {
      const id = 'cmd-y';
      final upper = Uri.parse('$imageRemoteBaseUrl/equipt/CMD-Y.png');
      // Lowercase candidate is not registered, so it fails first.
      httpClient.registerBytes(upper, [7, 7]);

      final result = await service.resolve(
        const ImageRequest(kind: CachedImageKind.moduleType, id: id),
      );

      expect(result.isReady, isTrue);
      expect(await File(result.filePath!).readAsBytes(), [7, 7]);
    });

    test('returns missing when all candidates fail', () async {
      final result = await service.resolve(
        const ImageRequest(kind: CachedImageKind.portrait, id: 'unknown'),
      );

      expect(result.status, ImageStatus.missing);
      expect(result.filePath, isNull);
    });

    test('returns missing for an invalid id without hitting the network',
        () async {
      final result = await service.resolve(
        const ImageRequest(kind: CachedImageKind.portrait, id: '../escape'),
      );

      expect(result.status, ImageStatus.missing);
      expect(httpClient.requestedUris, isEmpty);
    });

    test('two spellings of one file share the download', () async {
      final url = Uri.parse(
        '$imageRemoteBaseUrl/charpor/char_311_mudrok_summer_6.png',
      );
      httpClient.registerBytes(url, [6]);
      final results = await Future.wait([
        for (final id in [
          'char_311_mudrok_summer#6',
          'char_311_mudrok_summer_6'
        ])
          service.resolve(
            ImageRequest(kind: CachedImageKind.portraitCard, id: id),
          ),
      ]);

      expect(results.every((result) => result.isReady), isTrue);
      expect(httpClient.requestedUris, [url]);
    });

    group('the disk budget of the large images', () {
      /// Registers and resolves a 100-byte image, dated [minute]. Windows
      /// and Android date files too coarsely to tell two quick writes apart.
      Future<ResolvedImage> add(
        DartImageCacheService service,
        CachedImageKind kind,
        String id,
        int minute, {
        int bytes = 100,
      }) async {
        final descriptor = buildImageDescriptor(kind, id)!;
        httpClient.registerBytes(
          Uri.parse(descriptor.candidateUrls.first),
          List.filled(bytes, 1),
        );
        final result = await service.resolve(ImageRequest(kind: kind, id: id));
        final file = File(result.filePath!);
        if (file.existsSync()) {
          file.setLastModifiedSync(DateTime(2026, 1, 1, 0, minute));
        }
        return result;
      }

      Future<bool> stored(CachedImageKind kind, String id) =>
          repository.exists(buildImageDescriptor(kind, id)!.relativePath);

      late DartImageCacheService small;

      setUp(() {
        small = DartImageCacheService(
          httpClient: httpClient,
          repository: repository,
          largeImageBytes: 250,
        );
      });

      test('is 256 MiB', () {
        expect(service.largeImageBytes, 256 * 1024 * 1024);
      });

      test('drops the oldest of the three folders', () async {
        await add(small, CachedImageKind.storyImage, 'cg_1', 1);
        await add(small, CachedImageKind.mapPreview, 'main_01-07', 2);
        // Exactly what fits stays.
        expect(await stored(CachedImageKind.storyImage, 'cg_1'), isTrue);

        await add(small, CachedImageKind.fullArt, 'char_002_amiya_2', 3);
        expect(await stored(CachedImageKind.storyImage, 'cg_1'), isFalse);
        expect(await stored(CachedImageKind.mapPreview, 'main_01-07'), isTrue);
        expect(
          await stored(CachedImageKind.fullArt, 'char_002_amiya_2'),
          isTrue,
        );
      });

      test('a dropped image is downloaded again', () async {
        await add(small, CachedImageKind.storyImage, 'cg_1', 1);
        await add(small, CachedImageKind.storyImage, 'cg_2', 2);
        await add(small, CachedImageKind.storyImage, 'cg_3', 3);
        httpClient.requestedUris.clear();

        final again = await add(small, CachedImageKind.storyImage, 'cg_1', 4);
        expect(httpClient.requestedUris, hasLength(1));
        expect(File(again.filePath!).existsSync(), isTrue);
        expect(await stored(CachedImageKind.storyImage, 'cg_2'), isFalse);
      });

      test('keeps the image just written, whatever its size', () async {
        await add(small, CachedImageKind.fullArt, 'a_1', 1);
        final large = await add(
          small,
          CachedImageKind.fullArt,
          'a_2',
          2,
          bytes: 900,
        );
        expect(File(large.filePath!).existsSync(), isTrue);
        expect(await stored(CachedImageKind.fullArt, 'a_1'), isFalse);
      });

      test('leaves small images and unfinished downloads alone', () async {
        await add(small, CachedImageKind.itemIcon, '30012', 1, bytes: 500);
        await add(small, CachedImageKind.portraitCard, 'x_1', 2, bytes: 500);
        final part = File(
          await repository.pathFor('images/story/cg_9.png.part'),
        );
        await part.create(recursive: true);
        await part.writeAsBytes(List.filled(500, 1));

        await add(small, CachedImageKind.storyImage, 'cg_1', 3);
        await add(small, CachedImageKind.storyImage, 'cg_2', 4);

        expect(await stored(CachedImageKind.itemIcon, '30012'), isTrue);
        expect(await stored(CachedImageKind.portraitCard, 'x_1'), isTrue);
        expect(await stored(CachedImageKind.storyImage, 'cg_1'), isTrue);
        expect(await part.exists(), isTrue);
      });

      test('trim names what it removed and copes with missing folders',
          () async {
        await add(service, CachedImageKind.storyImage, 'cg_1', 1);
        await add(service, CachedImageKind.storyImage, 'cg_2', 2);
        expect(
          await repository.trim(
            ['images/story', 'images/nothing'],
            maxBytes: 0,
            keep: 'images/story/cg_2.png',
          ),
          ['images/story/cg_1.png'],
        );
      });
    });
  });
}
