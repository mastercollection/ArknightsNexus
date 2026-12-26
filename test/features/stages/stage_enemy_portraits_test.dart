import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/stages/stage_enemy_portraits.dart';
import 'package:arknight_nexus/features/stages/stage_playback.dart';
import 'package:arknight_nexus/features/stages/stage_player.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('decodes each portrait once and leaves the missing ones out',
      (tester) async {
    await tester.runAsync(() async {
      final service = _Images({
        'enemy_a': await _png(),
        'enemy_broken': Uint8List.fromList([1, 2, 3]),
      });
      var changes = 0;
      final portraits = StageEnemyPortraits(onChanged: () => changes++);
      expect(portraits.images, isEmpty);

      await portraits.load(service, {'enemy_a', 'enemy_b', 'enemy_broken'});

      expect(portraits.images.keys, ['enemy_a']);
      expect(changes, 1);
      expect(
        service.requests.map((request) => request.kind).toSet(),
        {CachedImageKind.enemyIcon},
      );
      final image = portraits.images['enemy_a']!;
      expect(image.debugDisposed, isFalse);

      // Another stage lets go of the pictures of the one before.
      await portraits.load(service, {'enemy_b'});
      expect(portraits.images, isEmpty);
      expect(image.debugDisposed, isTrue);
      portraits.dispose();
    });
  });

  testWidgets('a picture that arrives after the page closed is dropped',
      (tester) async {
    await tester.runAsync(() async {
      final service = _Images({'enemy_a': await _png()});
      var changes = 0;
      final portraits = StageEnemyPortraits(onChanged: () => changes++);
      final loading = portraits.load(service, {'enemy_a'});
      portraits.dispose();
      await loading;
      expect(portraits.images, isEmpty);
      expect(changes, 0);
    });
  });

  testWidgets('the map draws the portrait inside the ring of its enemy',
      (tester) async {
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(await _png());
      final portrait = (await codec.getNextFrame()).image;
      const green = ui.Color(0xFF00FF00);

      expect(await _centreOf({'enemy_a': portrait}), green);
      // The ring stays as it was for an enemy without a picture.
      expect(await _centreOf({'enemy_b': portrait}), isNot(green));
      expect(await _centreOf(const {}), isNot(green));

      final pictures = {'enemy_a': portrait};
      expect(_painter(pictures).shouldRepaint(_painter(const {})), isTrue);
      expect(_painter(pictures).shouldRepaint(_painter(pictures)), isFalse);
      portrait.dispose();
    });
  });
}

/// The colour at the centre of a one-tile map with one enemy on it.
Future<ui.Color> _centreOf(Map<String, ui.Image> portraits) async {
  const size = 100.0;
  final painter = _painter(portraits);
  final recorder = ui.PictureRecorder();
  painter.paint(ui.Canvas(recorder), const ui.Size(size, size));
  final image =
      await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final bytes = (await image.toByteData())!;
  final offset = (size ~/ 2 * size.toInt() + size ~/ 2) * 4;
  return ui.Color.fromARGB(
    bytes.getUint8(offset + 3),
    bytes.getUint8(offset),
    bytes.getUint8(offset + 1),
    bytes.getUint8(offset + 2),
  );
}

StageMapPainter _painter(Map<String, ui.Image> portraits) => StageMapPainter(
      detail: _detail,
      enemies: _enemies,
      lane: null,
      laneNumbers: _laneNumbers,
      portraits: portraits,
    );

const _laneNumbers = <int, int>{};
const _enemies = [
  EnemyOnMap(
    row: 0,
    col: 0,
    spawn: StageSpawn(
      time: 0,
      enemyId: 'enemy_a',
      count: 1,
      interval: 0,
      pathIndex: 0,
    ),
    enemy: null,
  ),
];
final _detail = StageDetail.fromJson({
  'stageId': 'test',
  'options': {
    'characterLimit': 8,
    'maxLifePoint': 3,
    'initialCost': 10,
    'maxCost': 99,
    'costIncreaseTime': 1,
  },
  'map': {
    'width': 1,
    'height': 1,
    'tiles': [
      {
        'tileKey': 'tile_road',
        'heightType': 'LOWLAND',
        'buildableType': 'MELEE',
        'passableMask': 'ALL',
      },
    ],
  },
});

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF00FF00), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(8, 8);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

class _Images implements ImageCacheService {
  _Images(this.images);

  final Map<String, Uint8List> images;
  final requests = <ImageRequest>[];

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    requests.add(request);
    final bytes = images[request.id];
    return bytes == null
        ? const ResolvedImage.missing()
        : ResolvedImage.bytes(bytes);
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}
