import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/packs/skins.dart';

/// The `skins` packs of KR and CN of 2026-12, trimmed to thirty outfits: the
/// ones the tests name and one release for each delay of the last half year.
/// Of TW and EN eight: the two TW does not have yet, one from EN and one from
/// CN, and releases of the last weeks.
SkinsData plannerFixture(String region) => SkinsData.fromJson(
      jsonDecode(
        File('test/features/skin_planner/fixtures/${region}_skins.json')
            .readAsStringSync(),
      ) as Map<String, Object?>,
    );

/// 2026-12-20, at noon wherever the test runs. In KR, two sales are then
/// announced, for the 23rd and the 25th.
final plannerNow = DateTime(2026, 12, 20, 12);

/// On sale since the 17th, until the 30th.
const onSaleId = 'char_219_meteo@summer#22';

/// From the 23rd: a new one with animated art, and a rerun.
const announcedId = 'char_002_amiya@sale#21';
const announcedRerunId = 'char_1037_amiya3@sale#13';

/// From the 25th.
const announcedLaterId = 'char_4198_christ@epoque#56';

/// CN had it from 2026-07-31.
const aheadId = 'char_478_kirara@epoque#57';

/// CN had it in 2023, and KR never.
const neverId = 'char_1001_amiya2@casc#1';

/// CN gives it away.
const aheadGiftId = 'char_1035_wisdel@game#9';

/// CN sold it again from 2026-08-21, KR last in January 2025.
const rerunAheadId = 'char_350_surtr@summer#9';

/// Last sold in the summer of 2024, in CN and in KR.
const pastId = 'char_2015_dusk@nian#7';

/// Never sold.
const giftId = 'char_498_inside@summer#22';
