import 'dart:async';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/skins/skins_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the names of a region do not stand in for those of the next', () async {
    final container = ProviderContainer(
      overrides: [
        regionSnapshotOfProvider.overrideWith(
          (ref, _) => ref.watch(regionProvider) == RegionCode.kr
              ? null
              : Completer<RegionSnapshot?>().future,
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(skinOperatorsProvider, (_, __) {});
    await pumpEventQueue();
    expect(container.read(skinOperatorsProvider).hasValue, isTrue);

    container.read(regionProvider.notifier).state = RegionCode.jp;
    await pumpEventQueue();
    final names = container.read(skinOperatorsProvider);
    expect(names.isLoading, isTrue);
    expect(names.hasValue, isFalse);
  });
}
