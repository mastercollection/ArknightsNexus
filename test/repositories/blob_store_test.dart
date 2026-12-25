import 'dart:io';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/repositories/file_blob_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_directories.dart';

const _validKeys = [
  'penguin/kr.json',
  'packs/kr/events/_.json',
  'packs/kr/events/_.json.meta',
  '_x',
  '0',
  'a-b/c_d.e',
  'console/nul_.json',
];

const _invalidKeys = [
  '',
  'A',
  'a b',
  '/a',
  '-a',
  '.a',
  './a',
  '../a',
  'a/../b',
  'a..b',
  'a//b',
  'a/',
  'a/./b',
  r'a\b',
  'a:b',
  'é',
  // One file with 'a' and 'a/b.json' on Windows.
  'a.',
  'a./b',
  'a/b.json.',
  // Devices on Windows, with or without an extension.
  'nul',
  'a/con',
  'a/aux.json',
  'com1/a',
  'a/lpt9.json.meta',
];

void main() {
  late Directory tempRoot;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('blob-store-test-');
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  final stores = <String, BlobStore Function()>{
    'MemoryBlobStore': MemoryBlobStore.new,
    'FileBlobStore': () => FileBlobStore(FakeAppDirectories(tempRoot)),
  };

  for (final MapEntry(key: name, value: create) in stores.entries) {
    group(name, () {
      late BlobStore store;

      setUp(() => store = create());

      test('reads back what was written', () async {
        expect(await store.read('a/b.json'), isNull);

        await store.write('a/b.json', [1, 2, 3]);
        await store.write('a/c.json', Uint8List(0));

        expect(await store.read('a/b.json'), [1, 2, 3]);
        expect(await store.read('a/c.json'), isEmpty);
      });

      test('a write replaces the blob', () async {
        await store.write('a', [1, 2, 3]);
        await store.write('a', [4]);

        expect(await store.read('a'), [4]);
      });

      test('deletes a blob, and nothing when there is none', () async {
        await store.write('a/b', [1]);
        await store.write('a/c', [2]);

        await store.delete('a/b');
        await store.delete('a/b');
        await store.delete('never/written');

        expect(await store.read('a/b'), isNull);
        expect(await store.read('a/c'), [2]);
      });

      test('keeps what the caller writes, not the list it passed', () async {
        final bytes = [1, 2, 3];
        await store.write('a', bytes);
        bytes[0] = 9;

        expect(await store.read('a'), [1, 2, 3]);
      });

      test('changes and reads of one key apply in call order', () async {
        final results = await Future.wait<Object?>([
          store.write('a/b.json', [1]),
          store.read('a/b.json'),
          store.write('a/b.json', [2]),
          store.read('a/b.json'),
          store.delete('a/b.json'),
          store.read('a/b.json'),
        ]);

        expect(results, [
          null,
          [1],
          null,
          [2],
          null,
          null,
        ]);
      });

      test('accepts lower case path-like keys', () async {
        for (final key in _validKeys) {
          await store.write(key, [key.length]);
        }
        for (final key in _validKeys) {
          expect(await store.read(key), [key.length], reason: key);
        }
      });

      test('refuses any other key', () async {
        for (final key in _invalidKeys) {
          final refused = throwsA(isA<InvalidInputFailure>());
          await expectLater(store.read(key), refused, reason: 'read "$key"');
          await expectLater(
            store.write(key, [1]),
            refused,
            reason: 'write "$key"',
          );
          await expectLater(store.delete(key), refused, reason: 'del "$key"');
        }
      });
    });
  }

  group('MemoryBlobStore', () {
    test('drops the least recently used blobs over its byte limit', () async {
      final store = MemoryBlobStore(maxBytes: 10);
      await store.write('a', List.filled(4, 1));
      await store.write('b', List.filled(4, 2));
      // Reading a makes b the oldest.
      expect(await store.read('a'), isNotNull);

      await store.write('c', List.filled(4, 3));

      expect(await store.read('b'), isNull);
      expect(await store.read('a'), isNotNull);
      expect(await store.read('c'), isNotNull);
    });

    test('counts a replaced blob once', () async {
      final store = MemoryBlobStore(maxBytes: 10);
      await store.write('a', List.filled(8, 1));
      await store.write('a', List.filled(2, 1));
      await store.write('b', List.filled(8, 2));

      expect(await store.read('a'), hasLength(2));
      expect(await store.read('b'), hasLength(8));
    });

    test('frees the bytes of a deleted blob', () async {
      final store = MemoryBlobStore(maxBytes: 10);
      await store.write('a', List.filled(8, 1));
      await store.delete('a');
      await store.write('b', List.filled(8, 2));
      await store.write('c', List.filled(2, 3));

      expect(await store.read('b'), isNotNull);
      expect(await store.read('c'), isNotNull);
    });

    test('does not keep a blob larger than the limit', () async {
      final store = MemoryBlobStore(maxBytes: 10);
      await store.write('small', [1]);

      await store.write('large', List.filled(11, 1));

      expect(await store.read('large'), isNull);
    });

    test('hands out blobs that cannot be changed', () async {
      final store = MemoryBlobStore();
      await store.write('a', [1, 2, 3]);

      final blob = (await store.read('a'))!;

      expect(() => blob[0] = 9, throwsUnsupportedError);
      expect(await store.read('a'), [1, 2, 3]);
    });
  });

  group('FileBlobStore', () {
    late FileBlobStore store;

    setUp(() => store = FileBlobStore(FakeAppDirectories(tempRoot)));

    File blobFile(String key) => File('${tempRoot.path}/cache/blobs/$key');

    test('writes one file per key under the cache root', () async {
      await store.write('packs/kr/events/_.json', [1, 2, 3]);

      expect(await blobFile('packs/kr/events/_.json').readAsBytes(), [1, 2, 3]);
    });

    test('leaves no temporary file behind', () async {
      await store.write('a/b.json', [1]);
      await store.write('a/b.json', [2]);

      final names = [
        await for (final entity in blobFile('a').parent.list(recursive: true))
          if (entity is File) entity.uri.pathSegments.last,
      ];
      expect(names, ['b.json']);
    });

    test('another store over the same folder reads the blobs', () async {
      await store.write('a/b.json', [1, 2]);

      final again = FileBlobStore(FakeAppDirectories(tempRoot));

      expect(await again.read('a/b.json'), [1, 2]);
    });

    test('writes to one key at the same time end with the last one', () async {
      await Future.wait([
        for (var i = 0; i < 8; i++) store.write('a/b.json', [i]),
      ]);

      expect(await store.read('a/b.json'), [7]);
    });

    test('a delete that overlaps a read of the same blob goes through',
        () async {
      // Large enough that the read still has the file open when the delete
      // is called, which Windows refuses.
      final blob = Uint8List(4 * 1024 * 1024);
      for (var round = 0; round < 8; round++) {
        await store.write('a/b.json', blob);

        final read = store.read('a/b.json');
        await store.delete('a/b.json');

        expect(await read, hasLength(blob.length), reason: 'round $round');
        expect(await store.read('a/b.json'), isNull, reason: 'round $round');
      }
    });

    test('a write waits for a reader outside the store to let go', () async {
      await store.write('a/b.json', [1]);
      final reader = await blobFile('a/b.json').open();
      final closed = Future<void>.delayed(
        const Duration(milliseconds: 50),
        reader.close,
      );

      await store.write('a/b.json', [2]);

      await closed;
      expect(await store.read('a/b.json'), [2]);
    });

    test('a delete waits for a reader outside the store to let go', () async {
      await store.write('a/b.json', [1]);
      final reader = await blobFile('a/b.json').open();
      final closed = Future<void>.delayed(
        const Duration(milliseconds: 50),
        reader.close,
      );

      await store.delete('a/b.json');

      await closed;
      expect(await blobFile('a/b.json').exists(), isFalse);
    });

    test('a delete queued behind a write removes what it wrote', () async {
      final written = store.write('a/b.json', [1]);
      final deleted = store.delete('a/b.json');
      await Future.wait([written, deleted]);

      expect(await store.read('a/b.json'), isNull);
    });
  });
}
