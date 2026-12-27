import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';

const _i18n = NexusI18n(RegionCode.kr);
const _operator = OperatorDetail(
  id: 'char_a',
  name: '아미야',
  codename: 'Amiya',
  rarity: 5,
  profession: 'CASTER',
  branch: 'Core Caster',
  thumbnailHue: 210,
  quote: '',
  archetypeDescription: '',
);

/// A page whose data failed to load offers to load it again: before, only
/// leaving the page or a sync did.
void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('${size.width}', () {
      Future<void> expectRetry(
        WidgetTester tester, {
        required String location,
        required String failure,
      }) async {
        final operators = _Operators();
        await pumpTool(
          tester,
          tool: fakeTool('other'),
          location: location,
          size: size,
          overrides: [
            operatorServiceProvider.overrideWithValue(operators),
            stageServiceProvider.overrideWithValue(_Stages(operators)),
            userDataServiceProvider.overrideWithValue(
              UserDataService(
                HomeMemoryUserDataRepository(
                  UserData(
                    selectedOperatorIds: const ['char_a'],
                    operatorPlans: [homePlan('char_a')],
                  ),
                ),
              ),
            ),
          ],
        );
        expect(find.text(_i18n.t(failure)), findsWidgets);
        final retry = find.text(_i18n.t('kit.retry'));
        await tester.ensureVisible(retry.first);
        operators.down = false;
        await tester.tap(retry.first);
        await tester.pumpAndSettle();
        expect(find.text(_i18n.t(failure)), findsNothing);
        expect(retry, findsNothing);
        expect(tester.takeException(), isNull);
      }

      testWidgets('operator list', (tester) async {
        await expectRetry(
          tester,
          location: '/operators',
          failure: 'operatorsList.states.errorTitle',
        );
        expect(find.text('아미야'), findsWidgets);
      });

      testWidgets('operator page', (tester) async {
        final operators = _Operators();
        await pumpTool(
          tester,
          tool: fakeTool('other'),
          location: '/operators/char_a',
          size: size,
          overrides: [operatorServiceProvider.overrideWithValue(operators)],
        );
        expect(
          find.text(_i18n.t('operatorDetail.states.errorTitle')),
          findsOneWidget,
        );
        operators.down = false;
        // Next to the list on PC, which has its own button before it.
        await tester.tap(find.text(_i18n.t('kit.retry')).last);
        await tester.pumpAndSettle();
        expect(
          find.text(_i18n.t('operatorDetail.states.errorTitle')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('detail-tabs')), findsOneWidget);
      });

      testWidgets('stage list', (tester) async {
        await expectRetry(
          tester,
          location: '/stages',
          failure: 'stages.loadFailed',
        );
      });

      testWidgets('plan on the home page', (tester) async {
        await expectRetry(
          tester,
          location: '/',
          failure: 'rd.home.plan.errorTitle',
        );
      });
    });
  }
}

/// Fails until [down] is false.
class _Operators extends HomeFakeOperatorService {
  _Operators() : super(details: const [_operator]);

  bool down = true;

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async =>
      down ? throw StateError('offline') : super.listOperators(query);

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      down
          ? throw StateError('offline')
          : super.getOperatorDetail(region, operatorId);
}

class _Stages implements StageService {
  const _Stages(this.operators);

  final _Operators operators;

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async =>
      operators.down ? throw StateError('offline') : const [];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
