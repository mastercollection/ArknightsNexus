import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/features/operators/sections/operator_files_section.dart';
import 'package:arknight_nexus/features/operators/sections/operator_sections.dart';
import 'package:arknight_nexus/features/operators/sections/operator_voice_section.dart';
import 'package:arknight_nexus/services/normalizers/packs/archive_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/voice_pack.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/archive/archive_fixture.dart';
import '../../../support/fixtures/packs/voice/voice_fixture.dart';
import '../../../support/tool_test_support.dart';
import '../../home/home_test_support.dart';

const phoneSize = Size(390, 844);
const pcSize = Size(1440, 900);

/// The KR fixtures of both packs as the site would publish them.
FakePackService fixturePacks() {
  final packs = FakePackService();
  for (final MapEntry(:key, :value) in archiveFixtureShards().entries) {
    packs.put(RegionCode.kr, archivePack, value, shard: key);
  }
  for (final MapEntry(:key, :value) in voiceFixtureShards().entries) {
    packs.put(RegionCode.kr, voicePack, value, shard: key);
  }
  return packs;
}

OperatorDetail sectionOperator(
  String id,
  String name, {
  List<OperatorModule> modules = const [],
}) {
  return OperatorDetail(
    id: id,
    name: name,
    codename: name,
    rarity: 6,
    profession: 'Sniper',
    branch: 'Heavyshooter',
    thumbnailHue: 0,
    quote: '',
    archetypeDescription: '',
    eliteCaps: const [50],
    modules: modules,
  );
}

/// Opens the page of [operator] with the files and voice sections, over
/// [packs], then its tab [tab].
Future<void> pumpOperatorTab(
  WidgetTester tester, {
  required OperatorDetail operator,
  required String tab,
  required FakePackService packs,
  Size size = phoneSize,
  String? nickname,
}) async {
  await pumpTool(
    tester,
    tool: fakeTool('other', available: false),
    location: '/operators/${operator.id}',
    size: size,
    overrides: [
      operatorServiceProvider.overrideWithValue(
        HomeFakeOperatorService(details: [operator]),
      ),
      packServiceProvider.overrideWithValue(packs),
      operatorSectionsProvider.overrideWithValue(
        const [operatorFilesSection, operatorVoiceSection],
      ),
      if (nickname != null)
        accountProfileProvider.overrideWith(
          (ref) => AccountProfile(
            region: 'kr',
            uid: '1',
            nickName: nickname,
            nickNumber: '',
            level: 1,
            syncedAt: DateTime.utc(2026),
          ),
        ),
    ],
  );
  await tapShown(tester, find.byKey(ValueKey('detail-tab-$tab')));
}

/// Scrolls [finder] into view, taps it and waits for the page.
Future<void> tapShown(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(
    tester.element(finder),
    alignment: 0.5,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
