import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/gallery/gallery_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/stories/stories_providers.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';
import 'package:arknight_nexus/services/pack_service.dart';
import 'package:arknight_nexus/services/story_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/stories/stories_fixture.dart';
import '../../support/fixtures/packs/stories/story_http.dart';
import '../../support/noop_app_logger.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';

const storiesI18n = NexusI18n(RegionCode.kr);

const storiesPhone = Size(390, 844);
const storiesDesktop = Size(1440, 900);

OperatorDetail storyOperator(
  String id,
  String name, {
  String? unreleasedSource,
}) =>
    OperatorDetail(
      id: id,
      name: name,
      codename: '',
      rarity: 5,
      profession: 'MEDIC',
      branch: 'physician',
      thumbnailHue: 0,
      quote: '',
      archetypeDescription: '',
      unreleasedSource: unreleasedSource,
    );

/// Rope, whose story the fixture has, Amiya, two operators of one name and
/// two the region does not have yet, one of them called like Amiya in CN.
final storyTestOperators = StoryOperators([
  storyOperator('char_236_rope', '로프'),
  storyOperator('char_002_amiya', '아미야'),
  storyOperator('char_1', '쌍둥이'),
  storyOperator('char_2', '쌍둥이'),
  storyOperator('char_3', '새 얼굴', unreleasedSource: 'cn'),
  storyOperator('char_4', '阿米娅', unreleasedSource: 'cn'),
]);

/// The same tool for the pages that link to it, whether or not it is there.
NexusTool withAvailability(NexusTool tool, {required bool available}) =>
    NexusTool(
      id: tool.id,
      slug: tool.slug,
      group: tool.group,
      icon: tool.icon,
      routes: tool.routes,
      available: available,
      order: tool.order,
    );

/// What a page of the stories is pumped with, and what it did to it.
class StoriesHarness {
  final http = FakeStoryHttp();
  final images = FakeImageCacheService();
  final userData = UserDataService(HomeMemoryUserDataRepository());

  /// The stored scripts.
  final store = MemoryBlobStore();

  /// What the events pack has.
  List<EventEntry> events = const [];
  List<UpcomingEvent> upcoming = const [];

  /// The "include unreleased" preference.
  bool includeUnreleased = true;

  /// What the region's snapshot has.
  Map<String, StageSummary> stages = const {};

  PackService packs = FakePackService()
    ..put(RegionCode.kr, storiesPack, storiesFixtureData());

  /// Gives KR what EN and CN have ahead of it.
  void addAhead() {
    packs = FakePackService()
      ..put(RegionCode.kr, storiesPack, storiesAheadFixtureData());
  }

  Future<void> pump(
    WidgetTester tester, {
    String? location,
    Size size = storiesPhone,
    bool gallery = true,
    ImageCacheService? imageCache,
    bool settle = true,
  }) =>
      pumpTool(
        tester,
        tool: storiesTool,
        location: location,
        size: size,
        settle: settle,
        otherTools: [
          withAvailability(eventsTool, available: true),
          withAvailability(galleryTool, available: gallery),
        ],
        overrides: [
          packServiceProvider.overrideWithValue(packs),
          userDataServiceProvider.overrideWithValue(userData),
          imageCacheServiceProvider.overrideWithValue(imageCache ?? images),
          eventsDataOfProvider.overrideWith(
            (ref, region) async =>
                EventsData(events: events, upcoming: upcoming),
          ),
          includeUnreleasedProvider.overrideWithValue(includeUnreleased),
          storyStagesOfProvider.overrideWith((ref, region) async => stages),
          storyOperatorsOfProvider
              .overrideWith((ref, region) async => storyTestOperators),
          storyServiceProvider.overrideWithValue(
            StoryService(
              packs: packs,
              httpClient: http,
              store: store,
              logger: NoopAppLogger(),
            ),
          ),
        ],
      );

  /// Ends the pages, which saves what they did, and gives what was saved.
  Future<Map<String, Object?>?> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    return userData.readToolState(storiesTool.id);
  }
}
