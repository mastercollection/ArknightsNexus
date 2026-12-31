import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/shared/story_cast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';

void main() {
  late FakePackService packs;
  late ProviderContainer container;
  setUp(() {
    packs = FakePackService();
    container = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        packServiceProvider.overrideWithValue(packs),
      ],
    );
    addTearDown(container.dispose);
  });

  test('is null while the pack is not published', () async {
    expect(
      await container.read(storyCastOfProvider(RegionCode.kr).future),
      isNull,
    );
  });

  test('any other failure is one', () async {
    packs.fail(RegionCode.kr, 'story_cast', PackUnavailableReason.network);
    await expectLater(
      container.read(storyCastOfProvider(RegionCode.kr).future),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });
}
