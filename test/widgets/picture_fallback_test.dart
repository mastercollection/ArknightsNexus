import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/enemies/enemy_widgets.dart';
import 'package:arknight_nexus/features/farm/farm_widgets.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/ui/nexus_media.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_image_cache_service.dart';

Future<void> _pump(WidgetTester tester, Widget child, {double scale = 1}) =>
    tester
        .pumpWidget(
          ProviderScope(
            overrides: [
              imageCacheServiceProvider
                  .overrideWithValue(FakeImageCacheService()),
            ],
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Material(child: Center(child: child)),
              ),
            ),
          ),
        )
        .then((_) => tester.pumpAndSettle());

void main() {
  testWidgets('an enemy without a picture shows its number, else a symbol',
      (tester) async {
    await _pump(
      tester,
      const EnemyPortrait(enemyId: 'nope', code: 'B1', size: 28),
    );
    expect(find.text('B1'), findsOneWidget);
    expect(find.byIcon(EnemyPortrait.unknownIcon), findsNothing);

    await _pump(tester, const EnemyPortrait(enemyId: 'nope', size: 28));
    expect(find.byIcon(EnemyPortrait.unknownIcon), findsOneWidget);
  });

  testWidgets('the letters of an item without a picture can be read',
      (tester) async {
    await _pump(tester, const ItemIcon(itemId: '', name: 'Wood', size: 32));
    expect(
      tester.widget<Text>(find.text('Wo')).style!.fontSize,
      greaterThanOrEqualTo(10),
    );

    await _pump(tester, const ItemIcon(itemId: '', name: 'Wood', size: 24));
    expect(find.byType(Text), findsNothing);
    expect(find.byType(Icon), findsOneWidget);
  });

  testWidgets('the week of a farm stage wraps at large text', (tester) async {
    await _pump(
      tester,
      const SizedBox(
        width: 300,
        child: FarmScheduleStrip(
          i18n: NexusI18n(RegionCode.en),
          schedule: FarmSchedule(days: [1, 2, 3], openToday: true),
        ),
      ),
      scale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
