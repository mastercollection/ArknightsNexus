import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/domain/packs/medals.dart';
import 'package:arknight_nexus/features/medals/medals_settings.dart';
import 'package:arknight_nexus/features/medals/medals_tool.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/noop_app_logger.dart';
import '../home/home_test_support.dart';

const _hidden = Medal(id: 'a', name: 'A', typeId: 'page', isHidden: true);
const _other = Medal(id: 'b', name: 'B', typeId: 'page', isHidden: true);
const _open = Medal(id: 'c', name: 'C', typeId: 'page');

void main() {
  late UserDataService userData;

  setUp(() => userData = UserDataService(HomeMemoryUserDataRepository()));

  Future<MedalsSettings> settings() async {
    final container = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        userDataServiceProvider.overrideWithValue(userData),
      ],
    );
    addTearDown(container.dispose);
    final settings = container.read(medalsSettingsProvider);
    while (!settings.isLoaded) {
      await Future<void>.delayed(Duration.zero);
    }
    return settings;
  }

  test('covers the hidden medals until each is uncovered', () async {
    final medals = await settings();
    expect(medals.isCovered(_open), isFalse);
    expect(medals.isCovered(_hidden), isTrue);
    final before = medals.coverRevision;
    medals.uncover(_hidden);
    expect(medals.coverRevision, greaterThan(before));
    expect(medals.isCovered(_hidden), isFalse);
    expect(medals.isCovered(_other), isTrue);
  });

  test('the switch uncovers all of them and covers them again', () async {
    final medals = await settings()
      ..uncover(_hidden)
      ..showHidden = true;
    expect(medals.isCovered(_other), isFalse);
    medals.showHidden = false;
    // Also the one uncovered by itself.
    expect(medals.isCovered(_hidden), isTrue);
  });

  test('the switch is as it was left, a medal uncovered by a tap is not',
      () async {
    (await settings()).showHidden = true;
    await pumpEventQueue();
    expect((await settings()).showHidden, isTrue);

    await userData.writeToolState(medalsTool.id, {'showHidden': 'yes'});
    expect((await settings()).showHidden, isFalse);
  });
}
