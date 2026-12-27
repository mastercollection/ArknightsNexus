import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/features/shared/preview_content.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';

const _data = PreviewData(
  bySource: {
    'cn': PreviewContent(terms: {'a': 'A', 'b': 'B'}),
    'en': PreviewContent(terms: {'c': 'C'}),
  },
);

void main() {
  late FakePackService packs;
  setUp(() => packs = FakePackService());

  Future<PreviewData> load(RegionCode region, String shard) {
    final container = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        packServiceProvider.overrideWithValue(packs),
      ],
    );
    addTearDown(container.dispose);
    final entry = previewShardOfProvider((region, shard));
    addTearDown(container.listen(entry, (_, __) {}).close);
    return container.read(entry.future);
  }

  test('loads the shard that was asked for', () async {
    packs.put(RegionCode.tw, previewPack, _data, shard: PreviewShard.enemies);
    final data = await load(RegionCode.tw, PreviewShard.enemies);
    expect(data.bySource.keys, ['cn', 'en']);
    expect(packs.loads, ['tw|preview|${PreviewShard.enemies}']);
  });

  test('is empty where nothing is published or nobody is ahead', () async {
    expect(
      (await load(RegionCode.kr, PreviewShard.items)).bySource,
      isEmpty,
    );
    packs.loads.clear();
    expect(
      (await load(RegionCode.cn, PreviewShard.items)).bySource,
      isEmpty,
    );
    expect(packs.loads, isEmpty);
  });

  test('any other failure is one', () async {
    for (final reason in PackUnavailableReason.values) {
      if (reason == PackUnavailableReason.notPublished) {
        continue;
      }
      packs.fail(RegionCode.kr, previewPack.id, reason);
      await expectLater(
        load(RegionCode.kr, PreviewShard.items),
        throwsA(isA<PackUnavailableFailure>()),
        reason: '$reason',
      );
    }
  });

  test('every entry goes with the region it comes from', () {
    expect(
      previewEntries(_data, (content) => content.terms.values.toList()),
      [('cn', 'A'), ('cn', 'B'), ('en', 'C')],
    );
  });
}
