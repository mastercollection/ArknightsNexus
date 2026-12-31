import 'dart:async';
import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart'
    show unreleasedLabel;
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import 'stories_test_support.dart';

const _first = 'level_main_01-01_beg';
const _second = 'level_main_01-01_end';

const _script = '''
[HEADER(key="title_test", is_skippable=true, fit_mode="BLACK_MASK")] 第一关（前）
[Background(image="bg_barracks")]
눈보라가 다가오고 있다.
[name="아미야"]{@nickname} 박사님!
[name="아미야"]괜찮으세요?
[name="쌍둥이"]누구지?
[Decision(options="괜찮아.;……", values="1;2")]
[Predicate(references="1")]
[name="아미야"]다행이에요.
[Predicate(references="2")]
[name="아미야"]박사님?
[Predicate(references="1;2")]
[Image(image="avg_1_1")]
[Background(image="bg_forest")]
<i>끝.</i>
''';

/// A picture of one pixel for every id but `avg_missing`.
class _Images implements ImageCacheService {
  final requests = <String>[];

  static final _pixel = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
    'WjR9awAAAABJRU5ErkJggg==',
  );

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    if (request.kind != CachedImageKind.storyImage) {
      return const ResolvedImage.missing();
    }
    requests.add(request.id);
    return request.id == 'avg_missing'
        ? const ResolvedImage.missing()
        : ResolvedImage.bytes(_pixel);
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

void main() {
  final t = storiesI18n.t;
  final location = storyEpisodePath('main_1', _first);

  late StoriesHarness harness;
  late _Images images;

  setUp(() {
    harness = StoriesHarness();
    images = _Images();
    harness.http.script('obt/main/$_first', _script);
  });

  Future<void> pump(
    WidgetTester tester, {
    String? at,
    Size size = storiesPhone,
  }) =>
      harness.pump(
        tester,
        location: at ?? location,
        size: size,
        imageCache: images,
      );

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await show(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder text(String text) => find.text(text, findRichText: true);

  /// A script of many lines, numbered from 0.
  String lines(int count) => [
        for (var i = 0; i < count; i++) '[name="$i번"]줄 $i',
      ].join('\n');

  for (final size in [storiesPhone, storiesDesktop]) {
    testWidgets('shows a script as a text at ${size.width.toInt()}',
        (tester) async {
      await pump(tester, size: size);

      expect(text('눈보라가 다가오고 있다.'), findsOneWidget);
      expect(text('박사님!'), findsOneWidget);
      expect(find.textContaining('第一关'), findsNothing);
      // Two lines of one speaker, then one in the open branch.
      expect(text('괜찮으세요?'), findsOneWidget);

      // Both answers; what follows the second one is a tap away.
      await show(tester, find.byKey(const ValueKey('story-branch-5.1')));
      expect(text('괜찮아.'), findsOneWidget);
      expect(text('다행이에요.'), findsOneWidget);
      expect(text('……'), findsOneWidget);
      expect(text('박사님?'), findsNothing);
      await tap(tester, 'story-branch-5.1');
      expect(text('박사님?'), findsOneWidget);
      expect(find.text('아미야'), findsWidgets);

      await show(tester, find.byKey(const Key('story-to-set')));
      expect(text('끝.'), findsOneWidget);
      expect(images.requests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [storiesPhone, storiesDesktop]) {
    testWidgets('reads a script of a region ahead at ${size.width.toInt()}',
        (tester) async {
      const path = 'activities/act52side/level_act52side_st01';
      harness
        ..addAhead()
        ..http.script(
          path,
          '[name="阿米娅"]{@nickname}博士！\n[name="歌蕾蒂娅"]海。',
          region: RegionCode.cn,
        );
      await pump(
        tester,
        at: storyEpisodePath('act52side', 'level_act52side_st01'),
        size: size,
      );
      expect(text('博士！'), findsOneWidget);
      expect(find.text(unreleasedLabel(storiesI18n, 'cn')), findsOneWidget);
      expect(
        find.text(t('stories.unreleased.note', {'source': 'CN'})),
        findsOneWidget,
      );
      expect(find.text(t('stories.unreleased.pictures')), findsOneWidget);
      expect(await harness.store.read('stories/cn/$path.txt'), isNotNull);
      expect(tester.takeException(), isNull);

      // An operator from there, by the name it has there.
      await tester.tap(find.text('阿米娅'));
      await tester.pumpAndSettle();
      expect(find.text(t('stories.speaker.note')), findsOneWidget);
    });
  }

  testWidgets('asks the region ahead again after a failure', (tester) async {
    harness
      ..addAhead()
      ..http.failure = const NetworkFailure('offline');
    await pump(
      tester,
      at: storyEpisodePath('act52side', 'level_act52side_st01'),
    );
    expect(find.byType(ToolFailureView), findsOneWidget);
    harness.http
      ..failure = null
      ..script(
        'activities/act52side/level_act52side_st01',
        '海。',
        region: RegionCode.cn,
      );
    await tester.tap(find.text(t('kit.retry')).first);
    await tester.pumpAndSettle();
    expect(text('海。'), findsOneWidget);
  });

  testWidgets('joins the parts of a tall picture', (tester) async {
    harness.http.script(
      'obt/main/$_first',
      '글\n[verticalbg(imagegroup="38_g17_2/38_g17_1", solidwidth=1280)]',
    );
    await pump(tester);
    expect(
      find.text(t('stories.picture.load', {'size': '2.6'})),
      findsOneWidget,
    );
    await tester.runAsync(() async {
      await tester
          .tap(find.byKey(const ValueKey('story-picture-38_g17_2/38_g17_1')));
      while (find.byType(RawImage).evaluate().length < 2) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    final [upper, lower] = [
      for (final index in [0, 1])
        tester.getRect(find.byType(RawImage).at(index)),
    ];
    expect(upper.bottomLeft, lower.topLeft);

    await tester.tap(find.byType(RawImage).first);
    await pumpToolFrames(tester);
    // One picture: nothing to go to.
    expect(find.byKey(const ValueKey('rd-image-viewer-close')), findsOneWidget);
    expect(find.byKey(const ValueKey('rd-image-viewer-next')), findsNothing);
    expect(
      find.byKey(const ValueKey('rd-image-viewer-position')),
      findsNothing,
    );
  });

  /// Opens the picture of [ids] in the text and gives the places of its
  /// parts, once there are [count].
  Future<List<Rect>> openGrid(
    WidgetTester tester,
    List<String> ids, {
    required int count,
    Size size = storiesPhone,
  }) async {
    harness.http.script(
      'obt/main/$_first',
      '글\n[gridbg(imagegroup="${ids.join('/')}", x=-640, fadetime=1)]',
    );
    await pump(tester, size: size);
    expect(
      find.text(t('stories.picture.load', {'size': '2.0'})),
      findsOneWidget,
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(ValueKey('story-picture-${ids.join('/')}')));
      while (find.byType(RawImage).evaluate().length < count) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(images.requests, ids);
    return [
      for (var i = 0; i < count; i++)
        tester.getRect(find.byType(RawImage).at(i)),
    ];
  }

  for (final size in [storiesPhone, storiesDesktop]) {
    testWidgets('shows a picture of two by two parts at ${size.width.toInt()}',
        (tester) async {
      const ids = [
        '53_g16_sunnyday_L1',
        '53_g16_sunnyday_R1',
        '53_g16_sunnyday_L2',
        '53_g16_sunnyday_R2',
      ];
      final [l1, r1, l2, r2] =
          await openGrid(tester, ids, count: 4, size: size);
      expect(l1.topRight, r1.topLeft);
      expect(l1.bottomLeft, l2.topLeft);
      expect(l1.bottomRight, r2.topLeft);
      expect(r2.width, moreOrLessEquals(l1.width));

      await tester.runAsync(() async {
        await tester.tap(find.byType(RawImage).first);
        while (find
            .byKey(const ValueKey('rd-joined-picture'))
            .evaluate()
            .isEmpty) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await pumpToolFrames(tester);
      expect(find.byKey(const ValueKey('rd-image-viewer-next')), findsNothing);
      // Parts of one pixel: a strip of them would be four times as wide.
      final whole =
          tester.getSize(find.byKey(const ValueKey('rd-joined-picture')));
      expect(whole.aspectRatio, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('keeps the parts of a grid in place when one is missing',
      (tester) async {
    final [l1, l2, r2] = await openGrid(
      tester,
      ['44_g14_1', 'avg_missing', '44_g14_3', '44_g14_4'],
      count: 3,
    );
    expect(l1.bottomLeft, l2.topLeft);
    expect(l1.bottomRight, r2.topLeft);
  });

  testWidgets('loads a picture after a tap', (tester) async {
    await pump(tester);
    await show(tester, find.byKey(const ValueKey('story-picture-avg_1_1')));
    expect(
      find.text(t('stories.picture.load', {'size': '1.3'})),
      findsOneWidget,
    );

    // Decoding a picture takes real time.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('story-picture-avg_1_1')));
      while (find.byType(RawImage).evaluate().isEmpty) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(images.requests, ['avg_1_1']);
    await tester.tap(find.byType(Image));
    await pumpToolFrames(tester);
    expect(find.byTooltip(t('kit.viewer.close')), findsOneWidget);
  });

  testWidgets('says that a picture is missing, without a broken frame',
      (tester) async {
    harness.http.script('obt/main/$_first', '글\n[Image(image="avg_missing")]');
    await pump(tester);
    await tap(tester, 'story-picture-avg_missing');
    expect(find.text(t('stories.picture.missing')), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    await tap(tester, 'story-picture-avg_missing');
    expect(images.requests, ['avg_missing', 'avg_missing']);
  });

  testWidgets('offers the backgrounds only when asked to', (tester) async {
    await pump(tester);
    final row = find.byKey(const ValueKey('story-picture-bg_barracks'));
    expect(row, findsNothing);

    await tester.tap(find.byKey(const Key('story-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('story-scene-pictures')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t('kit.viewer.close')));
    await tester.pumpAndSettle();
    expect(row, findsOneWidget);
    expect(find.text(t('stories.picture.load', {'size': '0.5'})), findsWidgets);
    expect(images.requests, isEmpty);
    expect((await harness.close(tester))!['scenes'], isTrue);
  });

  testWidgets('uses the name and the text size that were set', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('story-settings')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('story-doctor-name')), '라이카');
    await tester.tap(find.byKey(const Key('story-font-larger')));
    await tester.pumpAndSettle();
    expect(find.text('17'), findsOneWidget);
    expect(text('라이카 박사님!'), findsOneWidget);
    expect(
      tester
          .widget<RichText>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is RichText &&
                  widget.text.toPlainText() == '눈보라가 다가오고 있다.',
            ),
          )
          .text
          .style!
          .fontSize,
      17,
    );
    final saved = await harness.close(tester);
    expect(saved!['doctor'], '라이카');
    expect(saved['font'], 17);
  });

  testWidgets('leads from a speaker to the operator of that name',
      (tester) async {
    await pump(tester);
    // Two operators have this one.
    await tester.tap(find.text('쌍둥이'));
    await tester.pumpAndSettle();
    expect(find.text(t('stories.speaker.note')), findsNothing);

    await tester.tap(find.text('아미야').first);
    await tester.pumpAndSettle();
    expect(find.text(t('stories.speaker.note')), findsOneWidget);
    await tester.tap(find.byKey(const Key('story-speaker-open')));
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), '/operators/char_002_amiya');
  });

  testWidgets('leads to the stage the episode plays at', (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('story-stage')), findsNothing);
    await harness.close(tester);

    harness.stages = const {
      'main_01-01': StageSummary(
        stageId: 'main_01-01',
        code: '1-1',
        name: '고립된 성',
        zoneId: 'main_1',
        stageType: 'MAIN',
        difficulty: 'NORMAL',
        diffGroup: 'NONE',
        apCost: 6,
      ),
    };
    await pump(tester);
    final link = find.byKey(const Key('story-stage'));
    expect(
      find.descendant(
        of: link,
        matching: find.textContaining('1-1 고립된 성', findRichText: true),
      ),
      findsOneWidget,
    );
    await tester.tap(link);
    await pumpToolFrames(tester);
    expect(toolTopLocation(tester), StagesScreen.detailPath('main_01-01'));
  });

  testWidgets('leads to a coming stage from a story of a region ahead',
      (tester) async {
    harness.addAhead();
    (harness.packs as FakePackService).put(
      RegionCode.kr,
      previewPack,
      const PreviewData(
        bySource: {
          'cn': PreviewContent(
            stages: [
              StageSummary(
                stageId: 'act52side_st01',
                code: 'YW-ST-1',
                name: '羽兽盘旋',
                zoneId: 'act52side_zone1',
                stageType: 'ACTIVITY',
                difficulty: 'NORMAL',
                diffGroup: 'NONE',
                apCost: 0,
              ),
            ],
          ),
        },
      ),
      shard: PreviewShard.stages,
    );
    harness.http.script(
      'activities/act52side/level_act52side_st01',
      '海。',
      region: RegionCode.cn,
    );
    await pump(
      tester,
      at: storyEpisodePath('act52side', 'level_act52side_st01'),
    );
    await tester.tap(find.byKey(const Key('story-stage')));
    await pumpToolFrames(tester);
    expect(
      toolTopLocation(tester),
      StagesScreen.detailPath('act52side_st01'),
    );
  });

  testWidgets('goes to the next and the previous episode', (tester) async {
    harness.http.script('obt/main/$_second', '[name="지마"]그래.');
    await pump(tester);
    await tap(tester, 'story-next');
    expect(toolTopLocation(tester), storyEpisodePath('main_1', _second));
    expect(text('그래.'), findsOneWidget);
    expect(text('눈보라가 다가오고 있다.'), findsNothing);

    await tap(tester, 'story-previous');
    expect(toolTopLocation(tester), location);
    expect(text('눈보라가 다가오고 있다.'), findsOneWidget);
  });

  testWidgets('leads from the end to the set, wherever it was opened',
      (tester) async {
    final set = storySetPath('main_1');
    await harness.userData.writeToolState('stories', {
      'sets': [
        ['main_1', _first, 0],
      ],
    });

    // From the list: the set takes the reader's place.
    await pump(tester, at: storiesTool.path);
    await tester.tap(find.byKey(const Key('stories-resume')));
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), location);
    await tap(tester, 'story-to-set');
    expect(toolTopLocation(tester), set);
    toolRouter(tester).pop();
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), storiesTool.path);

    // From the set, also after another episode: back to it.
    unawaited(toolRouter(tester).push(set));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stories-set-read')));
    await tester.pumpAndSettle();
    await tap(tester, 'story-next');
    await tap(tester, 'story-to-set');
    expect(toolTopLocation(tester), set);
    toolRouter(tester).pop();
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), storiesTool.path);

    // With nothing below it.
    await tester.pumpWidget(const SizedBox());
    await pump(tester);
    await tap(tester, 'story-to-set');
    expect(toolTopLocation(tester), set);
    expect(toolRouter(tester).canPop(), isFalse);
  });

  testWidgets('leads from the last episode to the next set', (tester) async {
    await pump(tester, at: storyEpisodePath('main_1', 'level_main_01-03_end'));
    expect(find.text(t('stories.reader.end')), findsOneWidget);
    await tap(tester, 'story-next-set');
    expect(toolTopLocation(tester), storySetPath('main_6'));
  });

  testWidgets('comes back to the place it was left at', (tester) async {
    harness.http.script('obt/main/$_first', lines(200));
    await pump(tester);
    await show(tester, text('줄 60'));
    final saved = await harness.close(tester);
    final [setId, episodeId, block] = (saved!['sets']! as List).single as List;
    expect((setId, episodeId), ('main_1', _first));
    expect(block as int, inInclusiveRange(46, 60));

    await pump(tester);
    expect(text('줄 $block'), findsOneWidget);
    expect(text('줄 0'), findsNothing);
    expect(
      tester.getTopLeft(text('줄 $block')).dy,
      lessThan(storiesPhone.height / 4),
    );

    // The text above is there as well.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(text('줄 ${block - 3}'), findsOneWidget);
    expect(find.byKey(const Key('story-to-start')), findsNothing);
  });

  testWidgets('goes back to the beginning', (tester) async {
    harness.http.script('obt/main/$_first', lines(200));
    await harness.userData.writeToolState('stories', {
      'sets': [
        ['main_1', _first, 90],
      ],
    });
    await pump(tester);
    expect(text('줄 90'), findsOneWidget);
    await tester.tap(find.byKey(const Key('story-to-start')));
    await tester.pumpAndSettle();
    expect(text('줄 0'), findsOneWidget);
  });

  testWidgets('keeps the place when the text size changes', (tester) async {
    harness.http.script('obt/main/$_first', lines(200));
    await harness.userData.writeToolState('stories', {
      'sets': [
        ['main_1', _first, 90],
      ],
    });
    await pump(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('story-settings')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const Key('story-font-larger')));
      await tester.pumpAndSettle();
    }
    final saved = await harness.close(tester);
    final block = ((saved!['sets']! as List).single as List).last as int;
    expect(block, 103);
  });

  testWidgets('notes that an episode was read to its end', (tester) async {
    await pump(tester);
    await show(tester, find.byKey(const Key('story-to-set')));
    final saved = await harness.close(tester);
    expect(saved!['sets'], [
      ['main_1', _first, -1],
    ]);
  });

  testWidgets('says that there is no text upstream, and leads on',
      (tester) async {
    await pump(tester, at: storyEpisodePath('main_1', _second));
    expect(find.text(t('stories.reader.noText')), findsOneWidget);
    expect(find.byType(ToolFailureView), findsNothing);
    expect(find.byKey(const Key('story-next')), findsOneWidget);
    // Nothing was read.
    expect(await harness.close(tester), isNull);
  });

  testWidgets('tries again after a failure', (tester) async {
    harness.http.failure = const NetworkFailure('offline');
    await pump(tester);
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(find.text(t('kit.pack.network')), findsOneWidget);
    harness.http.failure = null;
    await tester.tap(find.text(t('kit.retry')).last);
    await tester.pumpAndSettle();
    expect(text('눈보라가 다가오고 있다.'), findsOneWidget);
  });

  testWidgets('says that the region lacks the episode', (tester) async {
    await pump(tester, at: storyEpisodePath('main_1', 'level_x'));
    expect(find.text(t('stories.set.missing')), findsOneWidget);
  });
}
