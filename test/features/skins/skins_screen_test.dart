import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/features/skin_planner/skin_planner_tool.dart';
import 'package:arknight_nexus/features/skins/outfit_widgets.dart';
import 'package:arknight_nexus/features/skins/skins_filter.dart';
import 'package:arknight_nexus/features/skins/skins_format.dart';
import 'package:arknight_nexus/features/skins/skins_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:arknight_nexus/widgets/cached_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/skins/skins_fixture.dart';
import '../../support/tool_test_support.dart';
import 'skins_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    skinsTestI18n.t(key, params);

/// Dates show in the zone of the machine the test runs on, so what a page
/// should show is made from the outfit; `skins_format_test.dart` has the
/// form itself.
final _dusk = skinsFixtureData().outfit('char_2015_dusk@nian#7')!;

final _gallery = find.byKey(const Key('skins-gallery'));

Finder _card(String id) => find.byKey(ValueKey(id));

/// The filter chip [label]; an outfit card may show the same words.
Finder _chip(String label) => find.widgetWithText(RdChip, label);

String _count(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('skins-count'))).data!;

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable:
        find.descendant(of: _gallery, matching: find.byType(Scrollable)),
  );
  await tester.pumpAndSettle();
}

Future<void> _openSheet(WidgetTester tester, String id) async {
  await _scrollTo(tester, _card(id));
  await tester.ensureVisible(_card(id));
  await tester.pumpAndSettle();
  await tester.tap(_card(id));
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [
    ('phone', skinsPhone),
    ('PC', skinsDesktop),
  ]) {
    testWidgets('$name: the outfits stand under their series', (tester) async {
      await pumpSkins(tester, size: size);

      expect(find.text(_t('skins.tool.title')), findsWidgets);
      expect(_count(tester), _t('skins.count', {'count': 18}));
      // The first series of the game's list with its first outfit.
      expect(
        find.descendant(of: _gallery, matching: find.text('테스트 컬렉션')),
        findsOneWidget,
      );
      expect(_card('char_002_amiya@sale#21'), findsOneWidget);
      expect(
        find.descendant(
          of: _card('char_002_amiya@sale#21'),
          matching: find.text(_t('skins.trait.onSale')),
        ),
        findsOneWidget,
      );
      expect(find.text('아미야'), findsWidgets);
      // A series far below the window builds no card, and loads no picture.
      if (size == skinsPhone) {
        final last = find.byKey(
          const ValueKey('char_1001_amiya2@casc#1'),
          skipOffstage: false,
        );
        expect(last, findsNothing);
      }
      await _scrollTo(tester, _card('char_1001_amiya2@casc#1'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: by release, the unreleased ones come first',
        (tester) async {
      await pumpSkins(tester, size: size);
      await tester.tap(find.text(_t('skins.order.newest')));
      await tester.pumpAndSettle();

      expect(find.text(_t('skins.section.unreleased')), findsOneWidget);
      final card = _card('char_1045_svash2@sale#20');
      // In the source's own words, with the badge.
      expect(
        find.descendant(of: card, matching: find.text('雪覆伦城')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.textContaining('CN')),
        findsOneWidget,
      );
      await _scrollTo(
        tester,
        find.text(_t('skins.section.year', {'year': 2026})),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: a card opens the outfit, a tap its full art',
        (tester) async {
      final images = RecordingImages();
      await pumpSkins(tester, size: size, images: images);
      await _openSheet(tester, 'char_2015_dusk@nian#7');

      final sheet = find.byType(RdSheetFrame);
      Finder inSheet(String text) =>
          find.descendant(of: sheet, matching: find.text(text));
      expect(inSheet('속세의 연기'), findsOneWidget);
      expect(inSheet('시'), findsOneWidget);
      expect(inSheet('0011 디자인/VI'), findsOneWidget);
      expect(inSheet('구매센터'), findsOneWidget);
      expect(inSheet(formatSkinDate(_dusk.releasedAt)), findsOneWidget);
      expect(_dusk.sales, hasLength(3));
      for (final sale in _dusk.sales) {
        expect(inSheet(formatOutfitSale(sale)), findsOneWidget);
      }
      expect(inSheet('시의 사복 중 하나.'), findsOneWidget);
      expect(inSheet(_t('skins.trait.dynamicArt')), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Up to here only the small pictures were asked for.
      expect(images.ids(CachedImageKind.fullArt), isEmpty);

      await tester.ensureVisible(inSheet(_t('skins.openArt')));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(_t('skins.openArt')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('시 · 속세의 연기'), findsOneWidget);
      // Two arts of her own, then the newer outfit, then this one.
      expect(find.text('4 / 4'), findsOneWidget);
      expect(
        images.ids(CachedImageKind.fullArt).toSet(),
        {'char_2015_dusk_nian#7'},
      );
      await tester.tap(find.byTooltip(_t('kit.viewer.previous')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('시 · 옥으로 된 벼루'), findsOneWidget);
    });
  }

  testWidgets('the search and the filters narrow the gallery', (tester) async {
    await pumpSkins(tester);
    await tester.enterText(find.byType(TextField), 'amiya');
    await tester.pumpAndSettle();
    expect(_count(tester), _t('skins.countOf', {'total': 18, 'count': 7}));

    await tester.tap(_chip(_t('skins.trait.onSale')));
    await tester.pumpAndSettle();
    expect(_count(tester), _t('skins.countOf', {'total': 18, 'count': 3}));
    expect(_card('char_1001_amiya2@sale#16'), findsOneWidget);
    expect(_card('char_002_amiya@winter#1'), findsNothing);

    await tester.enterText(find.byType(TextField), 'dusk');
    await tester.pumpAndSettle();
    expect(find.text(_t('skins.empty')), findsOneWidget);
    await tester.tap(find.text(_t('skins.empty.reset')));
    await tester.pumpAndSettle();
    expect(_count(tester), _t('skins.count', {'count': 18}));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('phone: the filters are in a sheet', (tester) async {
    await pumpSkins(tester, size: skinsPhone);
    expect(_chip('이벤트'), findsNothing);
    await tester.tap(find.byKey(const Key('skins-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(_chip('이벤트'));
    await tester.pumpAndSettle();
    expect(tester.widget<RdChip>(_chip('이벤트')).selected, isTrue);
    final events = skinsFixtureData()
        .outfits
        .where((outfit) => outfit.obtainGroup == '이벤트')
        .length;
    expect(
      _count(tester),
      _t('skins.countOf', {'total': 18, 'count': events}),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('unreleased outfits follow the preference', (tester) async {
    await pumpSkins(
      tester,
      includeUnreleased: false,
      grouping: SkinsGrouping.newest,
    );
    expect(_count(tester), _t('skins.count', {'count': 16}));
    expect(find.text(_t('skins.section.unreleased')), findsNothing);
  });

  testWidgets('the date of an unreleased outfit names its region',
      (tester) async {
    await pumpSkins(tester, grouping: SkinsGrouping.newest);
    await _openSheet(tester, 'char_1045_svash2@sale#20');
    final released =
        skinsFixtureData().outfit('char_1045_svash2@sale#20')!.releasedAt;
    expect(find.text('${formatSkinDate(released)} (CN)'), findsOneWidget);
    expect(find.text('采购中心'), findsOneWidget);
    // The operator is not in the snapshot: no link to a page without one.
    expect(find.text(_t('skins.openOperator')), findsNothing);
  });

  testWidgets('an outfit on sale counts down', (tester) async {
    await pumpSkins(tester);
    await _openSheet(tester, 'char_002_amiya@sale#21');
    expect(
      find.textContaining(_t('skins.sale.endsIn')),
      findsOneWidget,
    );
    // Leaves no timer behind.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the sheet leads to every art of the operator', (tester) async {
    await pumpSkins(tester);
    await _openSheet(tester, 'char_2015_dusk@nian#7');
    await tester.tap(find.text(_t('skins.openAll')));
    await tester.pumpAndSettle();
    expect(find.byType(RdSheetFrame), findsNothing);
    expect(find.text(_t('skins.arts.title')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('outfit-char_2015_dusk@nian#12')),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip(_t('kit.back')));
    await tester.pumpAndSettle();
    expect(_gallery, findsOneWidget);
  });

  group('the link to the planner', () {
    Future<void> open(
      WidgetTester tester,
      String id, {
      NexusTool? planner,
    }) async {
      await pumpTool(
        tester,
        tool: skinsTool,
        otherTools: [if (planner != null) planner],
        overrides: skinsOverrides(),
      );
      await _openSheet(tester, id);
    }

    final link = find.byKey(const Key('outfit-planner'));

    testWidgets('opens it with the outfit on top', (tester) async {
      await open(tester, 'char_2015_dusk@nian#7', planner: skinPlannerTool);
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byType(RdSheetFrame), findsNothing);
      expect(toolTopLocation(tester), '/tools/skin-planner');
      expect(
        find.byKey(const ValueKey('planner-card-char_2015_dusk@nian#7')),
        findsOneWidget,
      );
    });

    testWidgets('is not there without the planner', (tester) async {
      await open(tester, 'char_2015_dusk@nian#7');
      expect(link, findsNothing);
    });

    testWidgets('is not there while the planner is not available',
        (tester) async {
      await open(
        tester,
        'char_2015_dusk@nian#7',
        planner: fakeTool('skin_planner', available: false),
      );
      expect(link, findsNothing);
    });

    testWidgets('is not there for an outfit the store never sold',
        (tester) async {
      final unsold = skinsFixtureData().outfits.firstWhere(
            (outfit) => outfit.sales.isEmpty,
          );
      await open(tester, unsold.id, planner: skinPlannerTool);
      expect(link, findsNothing);
    });
  });

  testWidgets('a pack that cannot be had says so and can be retried',
      (tester) async {
    final packs = skinsFakePacks()
      ..fail(RegionCode.kr, 'skins', PackUnavailableReason.network);
    await pumpSkins(tester, size: skinsPhone, packs: packs);
    expect(find.text(_t('kit.pack.network')), findsOneWidget);
    final before = packs.loads.length;
    await tester.tap(find.text(_t('kit.retry')));
    await tester.pumpAndSettle();
    expect(packs.loads.length, before + 1);
  });

  testWidgets('without the texts the rest of an outfit shows', (tester) async {
    final packs = skinsFakePacks()
      ..fail(RegionCode.kr, 'skins_text', PackUnavailableReason.network);
    await pumpSkins(tester, packs: packs);
    // The gallery does without them.
    expect(packs.loads, isNot(contains('kr|skins_text|')));
    await _openSheet(tester, 'char_2015_dusk@nian#7');
    expect(find.text(formatOutfitSale(_dusk.sales.last)), findsOneWidget);
    expect(find.text(_t('kit.pack.network')), findsOneWidget);
  });

  group('another region', () {
    const jp = NexusI18n(RegionCode.jp);

    testWidgets('without its pack shows the failure, not the last outfits',
        (tester) async {
      final packs = skinsFakePacks()
        ..fail(RegionCode.jp, 'skins', PackUnavailableReason.network);
      await pumpSkins(
        tester,
        location: skinsOperatorPath('char_2015_dusk'),
        packs: packs,
      );
      expect(find.text('속세의 연기'), findsOneWidget);
      selectOtherRegion(tester);
      await tester.pumpAndSettle();
      expect(find.text('속세의 연기'), findsNothing);
      expect(find.text(jp.t('kit.pack.network')), findsOneWidget);

      final before = packs.loads.length;
      await tester.tap(find.text(jp.t('kit.retry')));
      await tester.pumpAndSettle();
      expect(packs.loads.sublist(before), ['jp|skins|']);
    });

    testWidgets('empties the gallery as well', (tester) async {
      await pumpSkins(tester);
      expect(_gallery, findsOneWidget);
      selectOtherRegion(tester);
      await tester.pumpAndSettle();
      expect(_gallery, findsNothing);
      expect(find.text(jp.t('kit.pack.notPublished')), findsOneWidget);
    });

    testWidgets('without its texts leaves none of the last ones in the sheet',
        (tester) async {
      final packs = skinsFakePacks()
        ..put(RegionCode.jp, skinsPack, skinsFixtureData())
        ..fail(RegionCode.jp, 'skins_text', PackUnavailableReason.network);
      await pumpSkins(tester, packs: packs);
      await _openSheet(tester, 'char_2015_dusk@nian#7');
      expect(find.text('시의 사복 중 하나.'), findsOneWidget);
      selectOtherRegion(tester);
      await tester.pumpAndSettle();
      expect(find.byType(RdSheetFrame), findsOneWidget);
      expect(find.text('시의 사복 중 하나.'), findsNothing);
      expect(find.text(jp.t('kit.pack.network')), findsOneWidget);
    });
  });

  testWidgets('the marks on a card explain themselves and pass a tap on',
      (tester) async {
    await pumpSkins(tester);
    const id = 'char_1001_amiya2@sale#16';
    await _scrollTo(tester, _card(id));
    final mark = find.descendant(
      of: _card(id),
      matching: find.byIcon(skinTraitIcon(SkinTrait.ownVoice)),
    );
    final label = _t('skins.trait.ownVoice');
    // The filter column has the word once.
    expect(find.text(label), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(mark));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(label), findsNWidgets(2));

    await tester.tap(mark);
    await tester.pumpAndSettle();
    expect(find.byType(RdSheetFrame), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (name, ready, key, kind) in [
    (
      'its card',
      {CachedImageKind.portraitCard},
      'rd-image-viewer-preview',
      CachedImageKind.portraitCard,
    ),
    (
      'the avatar without a card',
      <CachedImageKind>{},
      'rd-image-viewer-fallback-preview',
      CachedImageKind.portrait,
    ),
  ]) {
    testWidgets('until the full art is there the viewer shows $name',
        (tester) async {
      await pumpSkins(
        tester,
        images: RecordingImages(
          ready: ready,
          loading: const {CachedImageKind.fullArt},
        ),
      );
      await _openSheet(tester, 'char_2015_dusk@nian#7');
      await tester.tap(find.text(_t('skins.openArt')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final preview = tester.widget<CachedImage>(
        find.byKey(ValueKey(key)),
      );
      expect((preview.kind, preview.id), (kind, 'char_2015_dusk_nian#7'));
    });
  }

  testWidgets('a region without outfits says so', (tester) async {
    await pumpSkins(tester, packs: skinsFakePacks(data: SkinsData()));
    expect(find.text(_t('skins.noData')), findsOneWidget);
  });

  testWidgets('the thumbnail of a missing card is the avatar', (tester) async {
    final images = RecordingImages();
    await pumpSkins(tester, images: images);
    expect(
      images.ids(CachedImageKind.portraitCard),
      contains('char_002_amiya_sale#21'),
    );
    expect(
      images.ids(CachedImageKind.portrait),
      contains('char_002_amiya_sale#21'),
    );
  });

  testWidgets('the operator route opens from a link', (tester) async {
    await pumpSkins(tester, location: skinsOperatorPath('char_212_ansel'));
    expect(find.text('안셀'), findsOneWidget);
    expect(find.text('야간 카페'), findsOneWidget);
    expect(toolLocation(tester), '/tools/skins?operator=char_212_ansel');
    // No page below: back is the gallery.
    await tester.tap(find.byTooltip(_t('kit.back')));
    await tester.pumpAndSettle();
    expect(_gallery, findsOneWidget);
  });
}
