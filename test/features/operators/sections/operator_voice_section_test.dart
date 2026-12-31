import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/operators/sections/operator_voice_section.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/voice/voice_fixture.dart';
import 'sections_test_support.dart';

const _i18n = NexusI18n(RegionCode.kr);

String _t(String key, [Map<String, Object?> params = const {}]) =>
    _i18n.t('rd.operators.detail2.$key', params);

Finder _line(String set, int index) =>
    find.byKey(ValueKey('voice-line-$set-$index'));

void main() {
  for (final (name, size) in [('phone', phoneSize), ('PC', pcSize)]) {
    testWidgets('the voice on a $name: the cast, a dozen lines, then all',
        (tester) async {
      const id = 'char_340_shwaz';
      await pumpOperatorTab(
        tester,
        operator: sectionOperator(id, '슈바르츠'),
        tab: 'voice',
        packs: fixturePacks(),
        size: size,
      );

      expect(find.text('일본어'), findsOneWidget);
      expect(find.text('박신희'), findsOneWidget);
      expect(find.text('어시스턴트 임명'), findsOneWidget);
      expect(find.text(_t('unlock.trust', {'value': 40})), findsOneWidget);
      expect(_line(id, voiceLinePreview - 1), findsOneWidget);
      expect(_line(id, voiceLinePreview), findsNothing);

      const expand = ValueKey('voice-expand-$id');
      expect(find.text(_t('voice.showAll', {'count': 16})), findsOneWidget);
      await tapShown(tester, find.byKey(expand));
      expect(_line(id, 15), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapShown(tester, find.byKey(expand));
      expect(_line(id, voiceLinePreview), findsNothing);
    });
  }

  testWidgets('outfits and dialects are cards of their own', (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_2023_ling', '링'),
      tab: 'voice',
      packs: fixturePacks(),
    );
    // The dialect's voice actor stands with the others.
    expect(find.text('중국어(방언)'), findsNWidgets(2));
    expect(find.text(_t('voice.kind.language')), findsOneWidget);
    expect(find.text(_t('voice.kind.outfit')), findsOneWidget);
    expect(_line('char_2023_ling_nian#12', 0), findsNothing);

    await tapShown(tester, find.text('웅장한 서적'));
    expect(_line('char_2023_ling_nian#12', 0), findsOneWidget);
    // Four lines need no button.
    expect(
      find.byKey(const ValueKey('voice-expand-char_2023_ling_nian#12')),
      findsNothing,
    );
  });

  testWidgets('a set with the standard words says so', (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_427_vigil', '비질'),
      tab: 'voice',
      packs: fixturePacks(),
    );
    await tapShown(
      tester,
      find.byKey(const ValueKey('voice-set-char_427_vigil_ITA')),
    );
    expect(find.text(_t('voice.same')), findsOneWidget);
  });

  testWidgets('lines without a title are a card of texts alone',
      (tester) async {
    const id = 'char_1052_kalts2';
    await pumpOperatorTab(
      tester,
      operator: sectionOperator(id, '켈시'),
      tab: 'voice',
      packs: fixturePacks(),
    );
    expect(_line('${id}_EX', 0), findsNothing);

    await tapShown(tester, find.text(_t('voice.other')));
    expect(_line('${id}_EX', 2), findsOneWidget);
    expect(
      find.descendant(of: _line('${id}_EX', 0), matching: find.byType(Text)),
      findsOneWidget,
    );
    // The voice actors are those of the card above.
    expect(find.text('한채언'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the forms of Amiya are named by their class', (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_002_amiya', '아미야'),
      tab: 'voice',
      packs: fixturePacks(),
    );
    expect(find.text('아미야 · ${_i18n.profession('Medic')}'), findsOneWidget);
    expect(find.text('천만 개의 우주 속에서'), findsOneWidget);
  });

  testWidgets('the game calls the player Doctor without an account',
      (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_278_orchid', '오키드'),
      tab: 'voice',
      packs: fixturePacks(),
    );
    expect(
      find.textContaining('당신이 박사지?', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('and by the nickname with one', (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_278_orchid', '오키드'),
      tab: 'voice',
      packs: fixturePacks(),
      nickname: 'Tester',
    );
    expect(
      find.textContaining('당신이 Tester 박사지?', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('an unreleased operator has the original lines and the badge',
      (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator(voiceUnreleasedId, '初旬'),
      tab: 'voice',
      packs: fixturePacks(),
    );
    expect(find.text(_t('text.source', {'source': 'CN'})), findsOneWidget);
    expect(find.text('任命助理'), findsOneWidget);
    // The language itself is named in the app's language.
    expect(find.text('중국어(표준어)'), findsOneWidget);
  });

  testWidgets('missing lines and a missing pack', (tester) async {
    final packs = FakePackService()
      ..fail(RegionCode.kr, 'voice', PackUnavailableReason.notPublished);
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_340_shwaz', '슈바르츠'),
      tab: 'voice',
      packs: packs,
    );
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(find.text(_i18n.t('kit.pack.notPublished')), findsOneWidget);
  });

  testWidgets('an operator without a voice has an empty state', (tester) async {
    await pumpOperatorTab(
      tester,
      operator: sectionOperator('char_4019_ncdeer', '구색록'),
      tab: 'voice',
      packs: fixturePacks(),
    );
    expect(find.text(_t('voice.empty')), findsOneWidget);
  });
}
