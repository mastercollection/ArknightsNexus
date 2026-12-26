import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/operators/sections/operator_files_section.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/archive/archive_fixture.dart';
import 'sections_test_support.dart';

const _i18n = NexusI18n(RegionCode.kr);

String _t(String key, [Map<String, Object?> params = const {}]) =>
    _i18n.t('rd.operators.detail2.$key', params);

final _schwarz = sectionOperator('char_340_shwaz', '슈바르츠');

/// What the page asked of the archive; its header reads the gacha pack too.
List<String> _archiveLoads(FakePackService packs) => [
      for (final load in packs.loads)
        if (load.contains('|archive|')) load,
    ];

void main() {
  for (final (name, size) in [('phone', phoneSize), ('PC', pcSize)]) {
    group('the files on a $name', () {
      testWidgets('show contract, token, facts and exam at once',
          (tester) async {
        await pumpOperatorTab(
          tester,
          operator: _schwarz,
          tab: 'files',
          packs: fixturePacks(),
          size: size,
        );

        expect(find.text(_t('files.contract')), findsOneWidget);
        expect(
          find.textContaining('그림자 속에 숨어', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('슈바르츠의 증표'), findsOneWidget);
        // The facts as rows, without their brackets.
        expect(find.text('종족'), findsOneWidget);
        expect(find.text('필라인', findRichText: true), findsOneWidget);
        expect(find.textContaining('[종족]', findRichText: true), findsNothing);
        expect(find.text('물리적 강도'), findsOneWidget);
        // The other documents are closed, with what opens them.
        expect(find.text('임상 진단 분석'), findsOneWidget);
        expect(
          find.textContaining('방사선 검사 결과', findRichText: true),
          findsNothing,
        );
        expect(find.text(_t('unlock.trust', {'value': 25})), findsOneWidget);
        expect(find.text(_t('unlock.elite', {'elite': 2})), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(OperatorFilesPanel),
            matching: find.byType(UnreleasedBadge),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('open a document, then all, then none', (tester) async {
        await pumpOperatorTab(
          tester,
          operator: _schwarz,
          tab: 'files',
          packs: fixturePacks(),
          size: size,
        );

        await tapShown(tester, find.text('임상 진단 분석'));
        expect(
          find.textContaining('방사선 검사 결과', findRichText: true),
          findsOneWidget,
        );
        await tapShown(tester, find.text('임상 진단 분석'));
        expect(
          find.textContaining('방사선 검사 결과', findRichText: true),
          findsNothing,
        );

        await tapShown(tester, find.byKey(const ValueKey('files-toggle-all')));
        expect(
          find.textContaining('슈바르츠 같은 사람이', findRichText: true),
          findsOneWidget,
        );
        expect(find.text(_t('files.collapseAll')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tapShown(tester, find.byKey(const ValueKey('files-toggle-all')));
        expect(find.text('종족'), findsNothing);
      });
    });
  }

  testWidgets('the documents of a form name its class', (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_002_amiya', '아미야'),
      tab: 'files',
      packs: fixturePacks(),
    );
    expect(find.text('기본정보'), findsNWidgets(2));
    // Basic information, exam, profile and analysis of the medic.
    expect(find.text(_i18n.profession('Medic')), findsNWidgets(4));
    expect(
      find.text(_t('unlock.form', {'class': _i18n.profession('Guard')})),
      findsOneWidget,
    );
  });

  testWidgets('an unreleased operator has the original texts and the badge',
      (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator(archiveUnreleasedId, '初旬'),
      tab: 'files',
      packs: fixturePacks(),
    );
    final panel = find.byType(OperatorFilesPanel);
    expect(
      find.descendant(of: panel, matching: find.byType(UnreleasedBadge)),
      findsOneWidget,
    );
    expect(find.text(_t('text.source', {'source': 'CN'})), findsOneWidget);
    expect(find.text('基础档案'), findsOneWidget);
    expect(find.text('种族'), findsOneWidget);
  });

  testWidgets('an operator the pack does not know has an empty state',
      (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_9999_new', 'New'),
      tab: 'files',
      packs: fixturePacks(),
    );
    expect(find.text(_t('files.empty')), findsOneWidget);
  });

  testWidgets('a pack that cannot be had fails inside the tab and is retried',
      (tester) async {
    final packs = FakePackService()
      ..fail(RegionCode.kr, 'archive', PackUnavailableReason.network);
    await pumpOperatorTab(
      tester,
      operator: _schwarz,
      tab: 'files',
      packs: packs,
    );
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(find.text(_i18n.t('kit.pack.network')), findsOneWidget);
    expect(find.text('슈바르츠'), findsWidgets);

    await tapShown(tester, find.text(_i18n.t('kit.retry')));
    expect(_archiveLoads(packs), ['kr|archive|b04', 'kr|archive|b04']);
  });

  group('the module story', () {
    final operator = sectionOperator(
      'char_340_shwaz',
      '슈바르츠',
      modules: const [
        OperatorModule(
          uniEquipId: 'uniequip_001_shwaz',
          uniEquipName: '슈바르츠의 배지',
          uniEquipIcon: 'original',
          typeIcon: 'original',
          unlockEvolvePhase: 'PHASE_0',
          charId: 'char_340_shwaz',
          unlockLevel: 0,
          isSpecialEquip: false,
        ),
        OperatorModule(
          uniEquipId: 'uniequip_099_shwaz',
          uniEquipName: '새 모듈',
          uniEquipIcon: 'original',
          typeIcon: 'arc-x',
          unlockEvolvePhase: 'PHASE_2',
          charId: 'char_340_shwaz',
          unlockLevel: 60,
          isSpecialEquip: false,
        ),
      ],
    );

    for (final (name, size) in [('phone', phoneSize), ('PC', pcSize)]) {
      testWidgets('is loaded by its button and closes again on a $name',
          (tester) async {
        final packs = fixturePacks();
        await pumpOperatorTab(
          tester,
          operator: operator,
          tab: 'modules',
          packs: packs,
          size: size,
        );
        expect(_archiveLoads(packs), isEmpty);

        await tapShown(tester, find.byKey(const ValueKey('module-story-open')));
        expect(_archiveLoads(packs), ['kr|archive|b04']);
        expect(
          find.textContaining('오퍼레이터 슈바르츠는', findRichText: true),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('module-story-close')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('module-story')), findsNothing);
      });
    }

    testWidgets('that the pack does not have is said to be missing',
        (tester) async {
      await pumpOperatorTab(
        tester,
        operator: operator,
        tab: 'modules',
        packs: fixturePacks(),
      );
      await tapShown(tester, find.text('ARC-X'));
      await tapShown(tester, find.byKey(const ValueKey('module-story-open')));
      expect(find.text(_t('story.empty')), findsOneWidget);
    });

    testWidgets('of an unreleased operator says where it is from',
        (tester) async {
      await pumpOperatorTab(
        tester,
        operator: sectionOperator(
          archiveUnreleasedId,
          '初旬',
          modules: const [
            OperatorModule(
              uniEquipId: 'uniequip_001_renatu',
              uniEquipName: '初旬证章',
              uniEquipIcon: 'original',
              typeIcon: 'original',
              unlockEvolvePhase: 'PHASE_0',
              charId: archiveUnreleasedId,
              unlockLevel: 0,
              isSpecialEquip: false,
            ),
          ],
        ),
        tab: 'modules',
        packs: fixturePacks(),
      );
      await tapShown(tester, find.byKey(const ValueKey('module-story-open')));
      final story = find.byKey(const ValueKey('module-story'));
      expect(
        find.descendant(of: story, matching: find.byType(UnreleasedBadge)),
        findsOneWidget,
      );
      expect(find.text(_t('text.source', {'source': 'CN'})), findsOneWidget);
    });
  });
}
