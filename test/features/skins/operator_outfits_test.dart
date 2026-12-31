import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/features/operators/sections/operator_section.dart';
import 'package:arknight_nexus/features/operators/sections/operator_skins_section.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import 'skins_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    skinsTestI18n.t(key, params);

OperatorDetail _operator(String id, String name) => OperatorDetail(
      id: id,
      name: name,
      codename: '',
      archetypeDescription: '',
      quote: '',
      rarity: 6,
      profession: 'Caster',
      branch: '',
      thumbnailHue: 0,
    );

/// The section the way the operator page builds it.
Future<void> _pump(
  WidgetTester tester,
  OperatorDetail operator, {
  Size size = skinsPhone,
  FakePackService? packs,
  RecordingImages? images,
  bool includeUnreleased = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (images == null)
          imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
        ...skinsOverrides(
          packs: packs,
          images: images,
          includeUnreleased: includeUnreleased,
        ),
      ],
      child: MaterialApp(
        theme: NexusTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Builder(
              builder: (context) => operatorSkinsSection.builder(
                context,
                OperatorSectionContext(
                  operator: operator,
                  i18n: skinsTestI18n,
                  compact: size == skinsPhone,
                  onTermTap: (_, __) {},
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('the section is on', () {
    expect(operatorSkinsSection.available, isTrue);
    expect(operatorSkinsSection.titleKey, startsWith('skins.'));
  });

  for (final size in const [skinsPhone, skinsDesktop]) {
    testWidgets('$size: every art, with the class of a further form',
        (tester) async {
      await _pump(tester, _operator('char_002_amiya', '아미야'), size: size);

      expect(find.text(_t('skins.art.elite0')), findsOneWidget);
      expect(find.text(_t('skins.art.elite', {'elite': 1})), findsOneWidget);
      final elite2 = _t('skins.art.elite', {'elite': 2});
      expect(find.text(elite2), findsOneWidget);
      expect(
        find.text('$elite2 · ${skinsTestI18n.profession('Guard')}'),
        findsOneWidget,
      );
      for (final id in [
        'char_002_amiya@sale#21',
        'char_1001_amiya2@sale#16',
        'char_1037_amiya3@sale#13',
        'char_002_amiya@winter#1',
        'char_1001_amiya2@casc#1',
      ]) {
        expect(find.byKey(ValueKey('outfit-$id')), findsOneWidget, reason: id);
      }
      // The texts and the mark of a voice of its own.
      final voiced =
          find.byKey(const ValueKey('outfit-char_1001_amiya2@sale#16'));
      expect(
        find.descendant(
          of: voiced,
          matching: find.text(_t('skins.trait.ownVoice')),
        ),
        findsOneWidget,
      );
      expect(find.text('아미야의 사복 중 하나.'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('unreleased outfits follow the preference', (tester) async {
    await _pump(
      tester,
      _operator('char_002_amiya', '아미야'),
      includeUnreleased: false,
    );
    expect(
      find.byKey(const ValueKey('outfit-char_1001_amiya2@casc#1')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('outfit-char_002_amiya@sale#21')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a tap on an art opens the viewer there', (tester) async {
    final images = RecordingImages();
    await _pump(tester, _operator('char_2015_dusk', '시'), images: images);
    expect(images.ids(CachedImageKind.fullArt), isEmpty);
    await tester.tap(find.byKey(const ValueKey('art-char_2015_dusk#2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2 / 4'), findsOneWidget);
    expect(
      images.ids(CachedImageKind.fullArt).toSet(),
      {'char_2015_dusk_2'},
    );
  });

  testWidgets('an operator the pack does not have', (tester) async {
    await _pump(tester, _operator('char_nobody', '없음'));
    expect(find.text(_t('skins.arts.none')), findsOneWidget);
  });

  testWidgets('an operator without outfits says so', (tester) async {
    await _pump(tester, _operator('char_504_rguard', '가드'));
    expect(find.text(_t('skins.outfits.none')), findsOneWidget);
    expect(find.text(_t('skins.art.elite0')), findsOneWidget);
  });

  testWidgets('a pack that cannot be had fails in the section', (tester) async {
    await _pump(
      tester,
      _operator('char_2015_dusk', '시'),
      packs: skinsFakePacks()
        ..fail(RegionCode.kr, 'skins', PackUnavailableReason.notPublished),
    );
    expect(find.text(_t('kit.pack.notPublished')), findsOneWidget);
  });

  testWidgets('another region whose pack is slow or missing shows no old art',
      (tester) async {
    const jp = NexusI18n(RegionCode.jp);
    await _pump(
      tester,
      _operator('char_2015_dusk', '시'),
      packs: SlowRegionPacks(RegionCode.jp),
    );
    expect(find.text('속세의 연기'), findsOneWidget);
    selectOtherRegion(tester);
    await tester.pump();
    await tester.pump();
    expect(find.text('속세의 연기'), findsNothing);
    expect(find.byType(RdToolLoading), findsOneWidget);

    // Unmounted first: the overrides of a scope cannot change.
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(
      tester,
      _operator('char_2015_dusk', '시'),
      packs: skinsFakePacks()
        ..fail(RegionCode.jp, 'skins', PackUnavailableReason.network),
    );
    selectOtherRegion(tester);
    await tester.pumpAndSettle();
    expect(find.text('속세의 연기'), findsNothing);
    expect(find.text(jp.t('kit.pack.network')), findsOneWidget);
  });

  testWidgets('a sync that cannot load the pack again leaves the outfits',
      (tester) async {
    final packs = skinsFakePacks();
    await _pump(tester, _operator('char_2015_dusk', '시'), packs: packs);
    packs.fail(RegionCode.kr, 'skins', PackUnavailableReason.network);
    final before = packs.loads.length;
    ProviderScope.containerOf(tester.element(find.byType(Scaffold)))
        .read(dataRevisionProvider.notifier)
        .state++;
    await tester.pumpAndSettle();
    expect(packs.loads.length, greaterThan(before));
    expect(find.text('속세의 연기'), findsOneWidget);
    expect(find.text(_t('kit.pack.network')), findsNothing);
  });

  testWidgets('without the texts the failure shows once', (tester) async {
    await _pump(
      tester,
      _operator('char_2015_dusk', '시'),
      packs: skinsFakePacks()
        ..fail(RegionCode.kr, 'skins_text', PackUnavailableReason.network),
    );
    expect(find.text(_t('kit.pack.network')), findsOneWidget);
    expect(find.text('속세의 연기'), findsOneWidget);
  });
}
