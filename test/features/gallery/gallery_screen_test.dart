import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/gallery.dart';
import 'package:arknight_nexus/features/gallery/gallery_tool.dart';
import 'package:arknight_nexus/features/gallery/gallery_widgets.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart'
    show unreleasedLabel;
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/gallery_pack.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/gallery/gallery_fixture.dart';
import '../../support/text_fit.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'gallery_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    galleryI18n.t(key, params);

final _group = galleryFixtureData().group(prologue)!;

const _caption = '그 이름만 기억하고 있다면 충분하겠지. 그녀에겐, 네가 필요해.';

Finder _card(String id) => find.byKey(ValueKey(id));

Finder _in(String id, String text) =>
    find.descendant(of: _card(id), matching: find.text(text));

final _spoilers = find.byKey(const Key('gallery-spoilers'));
final _loadAll = find.byKey(const Key('gallery-load-all'));

String? _count(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('gallery-count'))).data;

String _buttonLabel(WidgetTester tester, Finder finder) =>
    tester.widget<RdButton>(finder).label;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, String list, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.descendant(
      of: find.byKey(Key(list)),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
}

const _joined = ValueKey('rd-joined-picture');

FakePackService _ahead() => FakePackService()
  ..put(RegionCode.kr, galleryPack, galleryAheadFixtureData());

void main() {
  for (final (name, size) in [
    ('phone', galleryPhone),
    ('PC', galleryDesktop),
  ]) {
    group(name, () {
      testWidgets('the stories stand under their storylines', (tester) async {
        final images = GalleryTestImages();
        await pumpGallery(tester, size: size, images: images);

        expect(find.text('내일을 위하여'), findsOneWidget);
        final tile = _card(prologue);
        expect(
          find.descendant(of: tile, matching: find.text('암흑 시대·상')),
          findsOneWidget,
        );
        expect(_in(prologue, _t('gallery.chapter.prologue')), findsOneWidget);
        expect(
          _in(prologue, _t('gallery.count', {'count': 7})),
          findsOneWidget,
        );
        expect(_count(tester), _t('gallery.count', {'count': 22}));
        await _scrollTo(tester, 'gallery-list', find.text('밀림의 화근'));
        expect(images.asked, isEmpty);
        expect(tester.takeException(), isNull);

        await _tap(tester, _card('setId_ssLine_act21mini'));
        expect(
          toolTopLocation(tester),
          galleryGroupPath('setId_ssLine_act21mini'),
        );
      });

      testWidgets('captions and pictures stay covered until tapped',
          (tester) async {
        final images = GalleryTestImages();
        await pumpGallery(
          tester,
          size: size,
          images: images,
          location: galleryGroupPath(prologue),
        );
        const id = 'cgId_mainline_0_1_1';

        expect(_in(id, '배회'), findsOneWidget);
        expect(find.text(_caption), findsNothing);
        expect(find.text(_t('gallery.picture.show')), findsNothing);

        await _tap(tester, _in(id, _t('gallery.spoilers.cover')));
        expect(_in(id, _caption), findsOneWidget);
        // Its size stands there before the tap that downloads it.
        expect(_in(id, _t('gallery.picture.show')), findsOneWidget);
        expect(
          _in(id, _t('gallery.picture.size', {'size': '1.3'})),
          findsOneWidget,
        );
        expect(images.asked, isEmpty);
        // The others are as they were.
        expect(
          _in('cgId_mainline_0_1_2', _t('gallery.spoilers.cover')),
          findsOneWidget,
        );

        await _tap(tester, _in(id, _t('gallery.picture.show')));
        expect(
          find.byKey(const ValueKey('gallery-picture-bg_0_babel')),
          findsOneWidget,
        );
        expect(images.asked.toSet(), {'bg_0_babel'});
        expect(tester.takeException(), isNull);
      });

      testWidgets('nothing loads while scrolling an open story',
          (tester) async {
        final images = GalleryTestImages();
        await pumpGallery(
          tester,
          size: size,
          images: images,
          location: galleryGroupPath(prologue),
        );
        await _tap(tester, _spoilers);
        expect(find.text(_caption), findsOneWidget);

        await _scrollTo(
          tester,
          'gallery-group-list',
          _card('cgId_mainline_0_1_7'),
        );
        expect(images.asked, isEmpty);
        expect(tester.takeException(), isNull);
      });

      testWidgets('one button loads all pictures and says how much that is',
          (tester) async {
        final images = GalleryTestImages(missing: {'avg_1_1'});
        await pumpGallery(
          tester,
          size: size,
          images: images,
          location: galleryGroupPath(prologue),
        );
        expect(
          _buttonLabel(tester, _loadAll),
          _t('gallery.loadAll', {'count': 8, 'size': '10'}),
        );
        expectTextsWhole(tester, _loadAll);

        await _tap(tester, _loadAll);

        expect(images.asked.toSet(), {
          for (final illustration in _group.illustrations)
            ...illustration.pictures,
        });
        expect(
          find.text(_t('gallery.loadAll.failed', {'count': 1})),
          findsOneWidget,
        );
        expect(_buttonLabel(tester, _loadAll), _t('kit.retry'));
        // Loaded, and still covered.
        expect(find.text(_t('gallery.spoilers.cover')), findsWidgets);
        expect(
          find.byKey(const ValueKey('gallery-picture-bg_0_babel')),
          findsNothing,
        );

        images.missing.clear();
        await _tap(tester, _loadAll);
        expect(_loadAll, findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('several pictures are the pages of one viewer',
          (tester) async {
        final images = GalleryTestImages();
        await pumpGallery(
          tester,
          size: size,
          images: images,
          location: galleryGroupPath(prologue),
        );
        await _tap(tester, _spoilers);
        const id = 'cgId_mainline_0_1_2';
        expect(
          _in(id, _t('gallery.picture.sizeEach', {'size': '1.3'})),
          findsOneWidget,
        );
        await _tap(
          tester,
          _in(id, _t('gallery.picture.showFirst', {'count': 2})),
        );
        expect(
          _in(id, _t('gallery.picture.count', {'count': 2})),
          findsOneWidget,
        );
        expect(images.asked.toSet(), {'avg_0_2'});

        await _tap(
          tester,
          find.bySemanticsLabel(
            _t('gallery.picture.open', {'title': '첫 번째 깨어남'}),
          ),
        );
        expect(find.text('1 / 2'), findsOneWidget);
        expect(images.asked.toSet(), {'avg_0_2'});

        await tester.tap(find.byKey(const ValueKey('rd-image-viewer-next')));
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(images.asked.toSet(), {'avg_0_2', 'avg_0_1'});
        expect(tester.takeException(), isNull);
      });

      testWidgets('a picture of parts is one picture', (tester) async {
        final images = GalleryTestImages();
        await pumpGallery(
          tester,
          size: size,
          images: images,
          location: galleryGroupPath('setId_mainline_2_6'),
        );
        await _tap(tester, _spoilers);
        final id = galleryFixtureData()
            .group('setId_mainline_2_6')!
            .illustrations
            .last
            .id;
        await _scrollTo(tester, 'gallery-group-list', _card(id));
        // The weight is that of both.
        expect(
          _in(
            id,
            _t('gallery.picture.sizeJoined', {'count': 2, 'size': '2.6'}),
          ),
          findsOneWidget,
        );
        expect(images.asked, isEmpty);

        // Its images are decoded in real time.
        await tester.runAsync(() async {
          await tester.tap(_in(id, _t('gallery.picture.show')));
          while (find.byKey(_joined).evaluate().isEmpty) {
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
        });
        await tester.pumpAndSettle();
        expect(images.asked.toSet(), {'50_g21_1', '50_g21_2'});
        // Two square images, one below the other.
        final rect = tester.getRect(find.byKey(_joined));
        expect(rect.height, moreOrLessEquals(rect.width * 2, epsilon: 0.1));

        await tester.tapAt(rect.center);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byKey(const ValueKey('rd-image-viewer-close')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rd-image-viewer-position')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('without one of its parts, the others stand alone',
          (tester) async {
        final images = GalleryTestImages(missing: {'50_g21_1'});
        await pumpGallery(
          tester,
          size: size,
          images: images,
          location: galleryGroupPath('setId_mainline_2_6'),
        );
        await _tap(tester, _spoilers);
        final id = galleryFixtureData()
            .group('setId_mainline_2_6')!
            .illustrations
            .last
            .id;
        await _scrollTo(tester, 'gallery-group-list', _card(id));
        await _tap(tester, _in(id, _t('gallery.picture.show')));
        expect(
          find.byKey(const ValueKey('gallery-picture-50_g21_2')),
          findsOneWidget,
        );
        expect(find.byKey(_joined), findsNothing);
      });

      testWidgets('stories of a region ahead are marked and not counted',
          (tester) async {
        await pumpGallery(tester, size: size, packs: _ahead());
        // The number of the region's own.
        expect(_count(tester), _t('gallery.count', {'count': 22}));
        const id = 'setId_ssLine_act53side';
        await _scrollTo(tester, 'gallery-list', _card(id));
        expect(_in(id, '直到大地变成一颗酸橙'), findsOneWidget);
        expect(_in(id, unreleasedLabel(galleryI18n, 'cn')), findsOneWidget);

        await _tap(tester, _card(id));
        expect(toolTopLocation(tester), galleryGroupPath(id));
        expect(
          find.text(
            galleryI18n.t('stories.unreleased.note', {'source': 'CN'}),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await pumpGallery(tester, size: size, packs: _ahead());
        await tester.enterText(find.byType(TextField), '纷飞的心意');
        await tester.pumpAndSettle();
        expect(
          _in(
            'cgId_ssLine_act53side_1',
            unreleasedLabel(galleryI18n, 'cn'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a picture that is not there leaves a line, not a frame',
          (tester) async {
        final images = GalleryTestImages(missing: {'075_mini01'});
        await pumpGallery(
          tester,
          size: size,
          images: images,
          location: galleryGroupPath('setId_ssLine_act21mini'),
        );
        await _tap(tester, _spoilers);
        const id = 'cgId_ssLine_act21mini_1';
        await _tap(tester, _in(id, _t('gallery.picture.show')));

        final line = _in(id, _t('gallery.picture.missing'));
        expect(line, findsOneWidget);
        expect(
          find.descendant(of: _card(id), matching: find.byType(AspectRatio)),
          findsNothing,
        );

        images.missing.clear();
        await _tap(tester, line);
        expect(
          find.byKey(const ValueKey('gallery-picture-075_mini01')),
          findsOneWidget,
        );
      });

      testWidgets('a picture that cannot be shown any more offers a retry',
          (tester) async {
        final images = GalleryTestImages();
        await pumpGallery(
          tester,
          size: size,
          images: images,
          location: galleryGroupPath('setId_ssLine_act21mini'),
        );
        await _tap(tester, _spoilers);
        const id = 'cgId_ssLine_act21mini_1';
        // There for the download, gone when the row asks for it.
        images.onAsked = () => images.missing.add('075_mini01');
        await _tap(tester, _in(id, _t('gallery.picture.show')));

        final line = _in(id, _t('gallery.picture.missing'));
        expect(line, findsOneWidget);
        expect(
          find.descendant(of: _card(id), matching: find.byType(AspectRatio)),
          findsNothing,
        );
        expect(images.asked, ['075_mini01', '075_mini01']);

        images
          ..onAsked = null
          ..missing.clear();
        await _tap(tester, line);
        expect(
          find.byKey(const ValueKey('gallery-picture-075_mini01')),
          findsOneWidget,
        );
        expect(line, findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the filter finds stories and illustrations', (tester) async {
        final images = GalleryTestImages();
        await pumpGallery(tester, size: size, images: images);
        await tester.enterText(find.byType(TextField), '암흑');
        await tester.pumpAndSettle();
        expect(find.byType(GalleryGroupTile), findsNWidgets(2));
        // Stories count too: no illustration has the word.
        expect(find.byType(GalleryIllustrationCard), findsNothing);
        expect(_count(tester), _t('gallery.search.count', {'count': 2}));

        // A word of a caption, which is covered.
        await tester.enterText(find.byType(TextField), '그녀에겐');
        await tester.pumpAndSettle();
        expect(_count(tester), _t('gallery.search.count', {'count': 0}));
        expect(find.text(_t('gallery.search.empty')), findsOneWidget);
        expect(find.text(_t('gallery.search.empty.hidden')), findsOneWidget);

        await _tap(tester, _spoilers);
        expect(find.byType(GalleryIllustrationCard), findsOneWidget);
        expect(find.text(_caption), findsOneWidget);
        expect(images.asked, isEmpty);

        await _tap(
          tester,
          find.byKey(const ValueKey('gallery-story-cgId_mainline_0_1_1')),
        );
        expect(toolTopLocation(tester), galleryGroupPath(prologue));
        expect(tester.takeException(), isNull);
      });

      testWidgets('large text fits', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpGallery(tester, size: size);
        expect(tester.takeException(), isNull);
        await pumpGallery(
          tester,
          size: size,
          location: galleryGroupPath(prologue),
        );
        await _tap(tester, _spoilers);
        await _tap(tester, _loadAll);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('of several pictures the first one can be of parts',
      (tester) async {
    await pumpGallery(
      tester,
      location: galleryGroupPath('g'),
      packs: FakePackService()
        ..put(
          RegionCode.kr,
          galleryPack,
          GalleryData(
            lines: [
              GalleryLine(
                id: 'l',
                name: 'L',
                groups: [
                  GalleryGroup(
                    id: 'g',
                    name: 'G',
                    illustrations: const [
                      GalleryIllustration(
                        id: 'i',
                        title: 'I',
                        caption: '',
                        pictures: ['a1', 'a2', 'b'],
                        joined: [
                          GalleryPage(['a1', 'a2'], vertical: true),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
    );
    await _tap(tester, _spoilers);
    expect(
      _in('i', _t('gallery.picture.showFirst', {'count': 2})),
      findsOneWidget,
    );
    expect(
      _in(
        'i',
        _t('gallery.picture.sizeJoinedFirst', {'count': 2, 'size': '2.6'}),
      ),
      findsOneWidget,
    );
  });

  testWidgets('nothing of a region ahead shows while the setting is off',
      (tester) async {
    await pumpGallery(tester, packs: _ahead(), includeUnreleased: false);
    final own = galleryFixtureData().lines.expand((line) => line.groups).length;
    expect(
      find.byType(GalleryGroupTile, skipOffstage: false),
      findsNWidgets(own),
    );
    await tester.enterText(find.byType(TextField), '纷飞的心意');
    await tester.pumpAndSettle();
    expect(find.text(_t('gallery.search.empty')), findsOneWidget);

    await pumpGallery(
      tester,
      packs: _ahead(),
      includeUnreleased: false,
      location: galleryGroupPath('setId_ssLine_act53side'),
    );
    expect(find.text(_t('gallery.group.missing')), findsOneWidget);
  });

  testWidgets('an empty result can be reset', (tester) async {
    await pumpGallery(tester);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    await _tap(tester, find.text(_t('gallery.search.reset')));
    expect(find.byType(GalleryGroupTile), findsWidgets);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
  });

  group('another region', () {
    Future<void> changeTo(WidgetTester tester, RegionCode region) async {
      ProviderScope.containerOf(
        tester.element(find.byType(RdToolPage).last),
      ).read(regionProvider.notifier).state = region;
      await tester.pumpAndSettle();
    }

    FakePackService packs() => FakePackService()
      ..put(RegionCode.kr, galleryPack, galleryFixtureData())
      ..put(RegionCode.cn, galleryPack, galleryFixtureData(RegionCode.cn));
    const chinese = NexusI18n(RegionCode.cn);

    testWidgets('clears the filter', (tester) async {
      await pumpGallery(tester, packs: packs());
      await tester.enterText(find.byType(TextField), '암흑');
      await tester.pumpAndSettle();
      await changeTo(tester, RegionCode.cn);

      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
      final groups =
          galleryFixtureData(RegionCode.cn).lines.expand((line) => line.groups);
      expect(find.byType(GalleryGroupTile), findsNWidgets(groups.length));
      expect(
        _count(tester),
        chinese.t('gallery.count', {
          'count': groups.fold<int>(
            0,
            (sum, group) => sum + group.illustrations.length,
          ),
        }),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows an open story in its words or says it is not there',
        (tester) async {
      final group =
          galleryFixtureData(RegionCode.cn).lines.single.groups.single;
      await pumpGallery(
        tester,
        packs: FakePackService()
          ..put(RegionCode.kr, galleryPack, galleryFixtureData())
          ..put(RegionCode.cn, galleryPack, galleryFixtureData(RegionCode.cn))
          ..put(RegionCode.en, galleryPack, GalleryData()),
        location: galleryGroupPath(prologue),
      );
      await changeTo(tester, RegionCode.en);
      expect(
        find.text(
          const NexusI18n(RegionCode.en).t('gallery.group.missing'),
        ),
        findsOneWidget,
      );

      await pumpGallery(
        tester,
        packs: packs(),
        location: galleryGroupPath(group.id),
      );
      await changeTo(tester, RegionCode.cn);
      expect(find.text(group.name), findsWidgets);
      expect(find.text(group.illustrations.single.title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('links into the reader', () {
    const id = 'level_main_00-01_beg';
    const card = 'cgId_mainline_0_1_5';

    testWidgets('lead to the episode and to the story', (tester) async {
      await pumpGallery(tester, location: galleryGroupPath(prologue));
      await _scrollTo(tester, 'gallery-group-list', _card(card));
      await _tap(
        tester,
        find.descendant(
          of: _card(card),
          matching: find.byKey(const ValueKey('gallery-episode-$id')),
        ),
      );
      expect(toolTopLocation(tester), storyEpisodePath('main_0', id));

      await pumpGallery(tester, location: galleryGroupPath(prologue));
      await _tap(tester, find.byKey(const Key('gallery-read-story')));
      expect(toolTopLocation(tester), storySetPath('main_0'));
    });

    testWidgets('are plain text without the reader', (tester) async {
      await pumpGallery(
        tester,
        location: galleryGroupPath(prologue),
        reader: false,
      );
      expect(find.byKey(const Key('gallery-read-story')), findsNothing);
      await _scrollTo(tester, 'gallery-group-list', _card(card));
      expect(_in(card, '0-1 붕괴 · 작전 전'), findsOneWidget);
      expect(find.byKey(const ValueKey('gallery-episode-$id')), findsNothing);
    });
  });

  testWidgets('the spoiler switch is remembered and covers again',
      (tester) async {
    final userData = UserDataService(HomeMemoryUserDataRepository());
    await pumpGallery(
      tester,
      location: galleryGroupPath(prologue),
      userData: userData,
    );
    await tester.tap(_in('cgId_mainline_0_1_1', _t('gallery.spoilers.cover')));
    await tester.pumpAndSettle();
    expect(find.text(_caption), findsOneWidget);
    await _tap(tester, _spoilers);
    expect(find.text(_t('gallery.spoilers.cover')), findsNothing);
    expect(
      await userData.readToolState(galleryTool.id),
      {'hideSpoilers': false},
    );

    await pumpGallery(
      tester,
      location: galleryGroupPath(prologue),
      userData: userData,
    );
    expect(find.text(_caption), findsOneWidget);

    await _tap(tester, _spoilers);
    expect(find.text(_caption), findsNothing);
    expect(
      await userData.readToolState(galleryTool.id),
      {'hideSpoilers': true},
    );
  });

  testWidgets('leaving a story ends "load all"', (tester) async {
    final images = GalleryTestImages(hold: true);
    await pumpGallery(tester, images: images);
    await _tap(tester, _card(prologue));
    await tester.tap(_loadAll);
    await pumpToolFrames(tester);
    expect(
      _buttonLabel(tester, _loadAll),
      _t('gallery.loadAll.progress', {'done': 0, 'total': 8}),
    );
    expect(images.asked, hasLength(4));

    toolRouter(tester).pop();
    await pumpToolFrames(tester);
    for (final id in images.asked.toList()) {
      images.release(id);
    }
    await tester.pumpAndSettle();
    expect(images.asked, hasLength(4));

    await _tap(tester, _card(prologue));
    expect(
      _buttonLabel(tester, _loadAll),
      _t('gallery.loadAll', {'count': 4, 'size': '5.2'}),
    );
  });

  testWidgets('the rest of "load all" can be stopped', (tester) async {
    final images = GalleryTestImages(hold: true);
    await pumpGallery(
      tester,
      images: images,
      location: galleryGroupPath(prologue),
    );
    await tester.tap(_loadAll);
    await pumpToolFrames(tester);
    await tester.tap(find.byKey(const Key('gallery-load-stop')));
    await pumpToolFrames(tester);
    expect(
      _buttonLabel(tester, _loadAll),
      _t('gallery.loadAll', {'count': 4, 'size': '5.2'}),
    );
  });

  for (final location in [null, galleryGroupPath(prologue)]) {
    testWidgets('without the pack, ${location ?? 'the list'} offers a retry',
        (tester) async {
      final packs = FakePackService();
      await pumpGallery(tester, location: location, packs: packs);
      expect(
        find.text(_t('kit.pack.${PackUnavailableReason.notPublished.name}')),
        findsOneWidget,
      );
      packs.put(RegionCode.kr, galleryPack, galleryFixtureData());
      await _tap(tester, find.text(_t('kit.retry')));
      expect(find.text('암흑 시대·상'), findsOneWidget);
    });
  }

  testWidgets('an empty pack and an unknown story say so', (tester) async {
    await pumpGallery(
      tester,
      packs: FakePackService()..put(RegionCode.kr, galleryPack, GalleryData()),
    );
    expect(find.text(_t('gallery.noData')), findsOneWidget);

    await pumpGallery(tester, location: galleryGroupPath('setId_none'));
    expect(find.text(_t('gallery.group.missing')), findsOneWidget);
    await _tap(tester, find.text(_t('gallery.group.missing.action')));
    expect(toolLocation(tester), galleryTool.path);
  });
}
