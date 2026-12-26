import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/operator_archive_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/archive/archive_fixture.dart';
import 'sections_test_support.dart';

void main() {
  group('OperatorArchiveService', () {
    test('loads only the shard of the operator', () async {
      final packs = fixturePacks();
      final service = OperatorArchiveService(packs);

      final archive = await service.archive(RegionCode.kr, 'char_340_shwaz');
      expect(archive!.tokenName, '슈바르츠의 증표');
      final data = await service.voices(RegionCode.kr, 'char_340_shwaz');
      expect(data!.voices.sets, hasLength(1));
      expect(data.languages['JP'], '일본어');
      expect(packs.loads, ['kr|archive|b04', 'kr|voice|b04']);
    });

    test('gives null for what the pack does not have', () async {
      final service = OperatorArchiveService(fixturePacks());
      expect(await service.archive(RegionCode.kr, 'char_999_new'), isNull);
      expect(await service.voices(RegionCode.kr, 'char_999_new'), isNull);
      expect(
        await service.moduleStory(RegionCode.kr, 'char_340_shwaz', 'none'),
        isNull,
      );
    });

    test('finds a module story and says where it is from', () async {
      final service = OperatorArchiveService(fixturePacks());
      final own = await service.moduleStory(
        RegionCode.kr,
        'char_340_shwaz',
        'uniequip_002_shwaz',
      );
      expect(own!.text, isNotEmpty);
      expect(own.unreleasedSource, isNull);

      final ahead = await service.moduleStory(
        RegionCode.kr,
        archiveUnreleasedId,
        'uniequip_001_renatu',
      );
      expect(ahead!.unreleasedSource, 'cn');
    });

    test('passes the failure of the pack on', () {
      expect(
        OperatorArchiveService(FakePackService())
            .archive(RegionCode.kr, 'char_340_shwaz'),
        throwsA(isA<PackUnavailableFailure>()),
      );
    });
  });

  group("the player's name", () {
    String address(String text, String doctor, [String nickname = '']) =>
        addressOperatorText(text, nickname: nickname, doctor: doctor);

    test('is the nickname of the account', () {
      expect(
        address('Are you Dr. {@nickname}?', 'Doctor', ' Raika '),
        'Are you Dr. Raika?',
      );
      expect(address('{@nickname} 박사님', '박사', 'Raika'), 'Raika 박사님');
    });

    test('is the word for Doctor without one, and only once', () {
      expect(address('Dr. {@nickname}, do I', 'Doctor'), 'Doctor, do I');
      expect(address('{@nickname} 박사님이시죠?', '박사'), '박사님이시죠?');
      expect(address('그러니 {@nickname}……', '박사'), '그러니 박사……');
      expect(address('您就是Dr.{@nickname}吗', '博士'), '您就是博士吗');
      expect(address('{@nickname}博士', '博士'), '博士');
      expect(address('Dr.{@nickname}がちゃんと', 'ドクター'), 'ドクターがちゃんと');
    });
  });

  test('italics are the only markup; titles in angle brackets stay', () {
    expect(operatorTextRuns('An <i>odd</i> word'), [
      (text: 'An ', italic: false),
      (text: 'odd', italic: true),
      (text: ' word', italic: false),
    ]);
    // One module text of the EN table closes with `</>`.
    expect(operatorTextRuns('<i>odd</>.'), [
      (text: 'odd', italic: true),
      (text: '.', italic: false),
    ]);
    // And one with a second `<i>`.
    expect(
      operatorTextRuns("'<i>Uchitel<i> Rankin: The pocket watch"),
      [
        (text: "'", italic: false),
        (text: 'Uchitel', italic: true),
        (text: ' Rankin: The pocket watch', italic: false),
      ],
    );
    expect(operatorTextRuns('<i>a</i> b <i>c</i>'), [
      (text: 'a', italic: true),
      (text: ' b ', italic: false),
      (text: 'c', italic: true),
    ]);
    expect(operatorTextRuns('<태양찬가>를 읽었다'), [
      (text: '<태양찬가>를 읽었다', italic: false),
    ]);
    expect(operatorTextRuns(''), isEmpty);
  });
}
