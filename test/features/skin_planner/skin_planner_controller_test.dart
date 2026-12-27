import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/skin_planner/skin_planner_controller.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import 'skin_planner_fixture.dart';

void main() {
  group('SkinPlannerState', () {
    test('has no price and no amount of its own', () {
      const state = SkinPlannerState();
      expect((state.owned, state.income, state.price), (null, 0, null));
      expect(state.priceOf(onSaleId), isNull);
      expect(state.toJson(), {'v': 1});
    });

    test('comes back from its document as it was', () {
      const state = SkinPlannerState(
        owned: 0,
        income: 7,
        price: 11,
        reruns: false,
        wanted: {onSaleId, aheadId},
        prices: {aheadId: 13, pastId: 5},
      );
      final back = SkinPlannerState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Map<String, Object?>,
      );
      expect(back.toJson(), state.toJson());
      expect((back.owned, back.income, back.price), (0, 7, 11));
      expect(back.reruns, isFalse);
      expect(back.wanted, {onSaleId, aheadId});
      expect(back.prices, {aheadId: 13, pastId: 5});
      expect(back.priceOf(aheadId), 13);
      expect(back.priceOf(onSaleId), 11);
    });

    test('takes what it can from a document that holds anything', () {
      final state = SkinPlannerState.fromJson({
        'owned': -3,
        'income': 'six',
        'price': 1e12,
        'reruns': 'no',
        'wanted': {onSaleId: 'x', '': 4, aheadId: 12.7},
        'prices': [1, 2],
      });
      expect((state.owned, state.income), (null, 0));
      expect(state.price, SkinPlannerState.maxAmount);
      expect(state.reruns, isTrue);
      expect(state.wanted, {onSaleId, aheadId});
      expect(state.prices, {aheadId: 12});
      expect(SkinPlannerState.fromJson(null).wanted, isEmpty);
      expect(SkinPlannerState.fromJson({'wanted': 3}).wanted, isEmpty);
    });

    test('stays under 32 KiB with every outfit chosen and priced', () {
      // The packs hold about 480 outfits with a sale; the longest id has 35
      // letters.
      final ids = [
        for (var i = 0; i < 600; i++) 'char_${1000 + i}_operator@collection#$i',
      ];
      final state = SkinPlannerState(
        owned: 99999,
        income: 99999,
        price: 99999,
        reruns: false,
        wanted: ids.take(300).toSet(),
        prices: {for (final id in ids) id: 99999},
      );
      final text = const JsonEncoder.withIndent('  ').convert(state.toJson());
      expect(utf8.encode(text).length, lessThan(32 * 1024));
    });
  });

  group('skinPlannerAheadOfProvider', () {
    Future<(SkinPlannerAhead, FakePackService)> ahead(
      RegionCode region, {
      RegionCode? fails,
    }) async {
      final packs = FakePackService();
      for (final code in ['kr', 'cn', 'en', 'tw']) {
        packs.put(RegionCode.parse(code), skinsPack, plannerFixture(code));
      }
      if (fails != null) {
        packs.fail(fails, 'skins', PackUnavailableReason.network);
      }
      final container = ProviderContainer(
        overrides: [packServiceProvider.overrideWithValue(packs)],
      );
      addTearDown(container.dispose);
      final provider = skinPlannerAheadOfProvider(region);
      final subscription = container.listen(provider, (_, __) {});
      addTearDown(subscription.close);
      return (await container.read(provider.future), packs);
    }

    test('loads CN for a region behind it', () async {
      final (result, _) = await ahead(RegionCode.kr);
      expect(result.data.keys, ['cn']);
      expect(result.failed, isEmpty);
    });

    test('loads EN too for a region that lists outfits from there', () async {
      final (result, _) = await ahead(RegionCode.tw);
      expect(result.data.keys, ['cn', 'en']);
      expect(result.failed, isEmpty);
    });

    test('loads nothing more for CN', () async {
      final (result, packs) = await ahead(RegionCode.cn);
      expect(result.data, isEmpty);
      expect(result.failed, isEmpty);
      expect(packs.loads.toSet(), {'cn|skins|'});
    });

    test('says which region could not be had', () async {
      final (kr, _) = await ahead(RegionCode.kr, fails: RegionCode.cn);
      expect(kr.data, isEmpty);
      expect(kr.failed, [RegionCode.cn]);

      final (tw, _) = await ahead(RegionCode.tw, fails: RegionCode.en);
      expect(tw.data.keys, ['cn']);
      expect(tw.failed, [RegionCode.en]);
    });
  });
}
