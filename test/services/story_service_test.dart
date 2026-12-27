import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/story_script.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';
import 'package:arknight_nexus/services/story_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_pack_service.dart';
import '../support/fixtures/packs/stories/stories_fixture.dart';
import '../support/noop_app_logger.dart';

const _kr = RegionCode.kr;
const _index = 'stories/index.json';

/// Answers with the text registered for a URI, 404 for any other, or as
/// [failure] says; [gate] holds the answers back.
class _Http implements NexusHttpClient {
  final texts = <Uri, String>{};
  final requests = <Uri>[];
  NetworkFailure? failure;
  Completer<void>? gate;
  int running = 0;
  int mostRunning = 0;

  void script(String path, String text, {RegionCode region = _kr}) =>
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

void main() {
  late _Http http;
  late BlobStore store;
  late FakePackService packs;
  var time = DateTime.utc(2026, 12, 27);

  /// A session of the app over the same store.
  StoryService session() => StoryService(
        packs: packs,
        httpClient: http,
        store: store,
        logger: NoopAppLogger(),
        clock: () => time = time.add(const Duration(minutes: 1)),
      );

  setUp(() {
    http = _Http();
    store = MemoryBlobStore();
    packs = FakePackService();
  });

  String keyOf(String path) => 'stories/kr/$path.txt';

  Future<bool> isStored(String path) async =>
      await store.read(keyOf(path)) != null;

  Future<List<String>> indexed() async {
    final bytes = await store.read(_index);
    return (jsonDecode(utf8.decode(bytes!)) as Map<String, Object?>)
        .keys
        .toList();
  }

  test('loads the index from the pack', () async {
    packs.put(_kr, storiesPack, storiesFixtureData());
    expect((await session().load(_kr)).sets, hasLength(12));
    await expectLater(
      session().load(RegionCode.en),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });

  group('a script', () {
    test('is downloaded once, for this session and the next', () async {
      http.script('obt/main/a', '[name="아미야"]박사님!');
      final first = session();
      final both = await Future.wait([
        first.script(_kr, 'obt/main/a'),
        first.script(_kr, 'obt/main/a'),
      ]);
      expect((both.first!.blocks.single as StoryLine).speaker, '아미야');
      expect(identical(both.first, both.last), isTrue);
      await first.settled;

      await first.script(_kr, 'obt/main/a');
      await session().script(_kr, 'obt/main/a');
      expect(http.requests, [_kr.descriptor.storyUri('obt/main/a')]);
    });

    test('that upstream lacks is null, and nothing is stored', () async {
      final service = session();
      expect(await service.script(_kr, 'x/none'), isNull);
      expect(await service.script(_kr, 'x/none'), isNull);
      await service.settled;
      expect(http.requests, hasLength(1));
      expect(await isStored('x/none'), isFalse);
      expect(await store.read(_index), isNull);
    });

    test('that cannot be downloaded fails and is asked for again', () async {
      final service = session();
      http.failure = const NetworkFailure('offline');
      await expectLater(
        service.script(_kr, 'a'),
        throwsA(isA<NetworkFailure>()),
      );
      http
        ..failure = null
        ..script('a', '글');
      expect(await service.script(_kr, 'a'), isNotNull);
    });

    test('is another one in another region', () async {
      http
        ..script('a', '글')
        ..script('a', 'Text', region: RegionCode.en);
      final service = session();
      await service.script(_kr, 'a');
      final english = await service.script(RegionCode.en, 'a');
      expect((english!.blocks.single as StoryNarration).text.plain, 'Text');
    });
  });

  group('the stored scripts', () {
    Future<void> read(StoryService service, Iterable<int> numbers) async {
      for (final number in numbers) {
        http.script('s/$number', 'n$number');
        await service.script(_kr, 's/$number');
      }
      await service.settled;
    }

    test('are the 60 read last, whichever session read them', () async {
      const limit = StoryService.maxStoredScripts;
      await read(session(), [for (var i = 1; i <= 40; i++) i]);
      // Read again: now the newest.
      await read(session(), [1]);

      await read(session(), [for (var i = 41; i <= limit; i++) i]);
      expect(await isStored('s/2'), isTrue);

      await read(session(), [limit + 1]);
      expect(await isStored('s/1'), isTrue);
      expect(await isStored('s/2'), isFalse);
      expect(await isStored('s/3'), isTrue);
      expect(await isStored('s/${limit + 1}'), isTrue);
      expect(await indexed(), hasLength(limit));
    });

    test('are still read when the index is damaged', () async {
      await read(session(), [1, 2]);
      await store.write(_index, utf8.encode('{"stories/kr/s/1.txt":'));
      http.requests.clear();

      final service = session();
      expect(await service.script(_kr, 's/2'), isNotNull);
      await service.settled;
      expect(http.requests, isEmpty);
      // It is known again; the other one once it is read.
      expect(await indexed(), [keyOf('s/2')]);
      await read(service, [1]);
      expect(await indexed(), [keyOf('s/2'), keyOf('s/1')]);
      expect(http.requests, isEmpty);
    });

    test('are not needed for reading', () async {
      store = _BrokenStore();
      http.script('a', '글');
      final service = session();
      expect(await service.script(_kr, 'a'), isNotNull);
      await service.settled;
      expect(await service.script(_kr, 'a'), isNotNull);
      expect(http.requests, hasLength(1));
    });
  });

  group('a synopsis', () {
    test('is the file under [uc]info, kept for the session', () async {
      http.script('[uc]info/obt/main/a', '\uFEFF박사는 \r\n깨어났다.\n');
      final service = session();
      expect(
        await service.synopsis(_kr, 'info/obt/main/a'),
        '박사는 \n깨어났다.',
      );
      await service.synopsis(_kr, 'info/obt/main/a');
      expect(http.requests, hasLength(1));
      expect(await store.read(_index), isNull);
    });

    test('can be missing, in the table or upstream', () async {
      final service = session();
      expect(await service.synopsis(_kr, ''), isNull);
      expect(http.requests, isEmpty);
      expect(await service.synopsis(_kr, 'info/none'), isNull);
    });

    test('waits while four others are fetched', () async {
      final gate = http.gate = Completer();
      final service = session();
      final all = [
        for (var i = 0; i < 11; i++) service.synopsis(_kr, 'info/$i'),
      ];
      await pumpEventQueue();
      expect(http.requests, hasLength(StoryService.maxSynopsisRequests));

      gate.complete();
      await Future.wait(all);
      expect(http.requests, hasLength(11));
      expect(http.mostRunning, StoryService.maxSynopsisRequests);
    });

    test('that fails leaves its place to the next one', () async {
      http.failure = const NetworkFailure('offline');
      final service = session();
      final failures = await Future.wait([
        for (var i = 0; i < 9; i++)
          service.synopsis(_kr, 'info/$i').then<Object?>(
                (_) => null,
                onError: (Object error) => error,
              ),
      ]);
      expect(failures, everyElement(isA<NetworkFailure>()));
      http
        ..failure = null
        ..script('[uc]info/1', '글');
      expect(await service.synopsis(_kr, 'info/1'), '글');
    });
  });
}

class _BrokenStore implements BlobStore {
  @override
  Future<Uint8List?> read(String key) async => throw const CacheFailure('read');

  @override
  Future<void> write(String key, List<int> bytes) async =>
      throw const CacheFailure('write');

  @override
  Future<void> delete(String key) async => throw const CacheFailure('delete');
}
