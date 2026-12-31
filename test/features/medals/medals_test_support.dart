import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/medals.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/features/medals/medals_providers.dart';
import 'package:arknight_nexus/features/medals/medals_tool.dart';
import 'package:arknight_nexus/features/medals/medals_widgets.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/medals_pack.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/medals/medals_fixture.dart';
import '../../support/tool_test_support.dart';

const medalsTestI18n = NexusI18n(RegionCode.kr);

const medalsPhone = Size(390, 844);
const medalsDesktop = Size(1440, 900);

/// In the rerun of `act43side`, which gives its rewards until 2027-01-08.
const medalsTestNowSeconds = 1798300000;

DateTime medalsTestNow() =>
    DateTime.fromMillisecondsSinceEpoch(medalsTestNowSeconds * 1000);

FakePackService medalsFakePacks([MedalsData? data]) => FakePackService()
  ..put(RegionCode.kr, medalsPack, data ?? medalsFixtureData());

/// The medals of the fixture, which cannot be loaded while [isOffline].
class OfflineMedalsPacks extends FakePackService {
  OfflineMedalsPacks() {
    put(RegionCode.kr, medalsPack, medalsFixtureData());
  }

  bool isOffline = true;

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) {
    if (isOffline) {
      throw PackUnavailableFailure(
        'offline',
        packId: spec.id,
        reason: PackUnavailableReason.network,
      );
    }
    return super.load(region, spec, shard: shard);
  }
}

/// Expects each of the medals' tiles to show its texts to the end. A text
/// that ends in an ellipsis does so without any exception.
void expectTilesWhole(WidgetTester tester) {
  final texts = tester.renderObjectList<RenderParagraph>(
    find.descendant(
      of: find.byType(MedalTile),
      matching: find.byType(RichText),
    ),
  );
  expect(texts, isNotEmpty);
  for (final text in texts) {
    expect(
      text.didExceedMaxLines,
      isFalse,
      reason: text.text.toPlainText(),
    );
  }
}

/// Pumps the app at [location] with the medals of the fixture.
Future<void> pumpMedals(
  WidgetTester tester, {
  String location = '/tools/medals',
  Size size = medalsDesktop,
  bool includeUnreleased = true,
  FakePackService? packs,
  List<NexusTool> otherTools = const [],
  List<Override> overrides = const [],
  bool settle = true,
}) =>
    pumpTool(
      tester,
      tool: medalsTool,
      location: location,
      size: size,
      otherTools: otherTools,
      settle: settle,
      overrides: [
        packServiceProvider.overrideWithValue(packs ?? medalsFakePacks()),
        medalsClockProvider.overrideWithValue(medalsTestNow),
        includeUnreleasedProvider.overrideWithValue(includeUnreleased),
        ...overrides,
      ],
    );
