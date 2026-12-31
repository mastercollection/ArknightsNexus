import 'package:flutter/foundation.dart';

import '../../../domain/packs/ra_sand.dart';
import 'ra_sand_links.dart';
import 'ra_sand_routes.dart';

/// The names the pack leaves to the region's snapshot: enemies and devices.
/// Without the snapshot an entry is called by its id.
@immutable
class RaSandNames {
  const RaSandNames({
    this.enemies = const {},
    this.traps = const {},
    this.items = const {},
  });

  final Map<String, String> enemies;
  final Map<String, String> traps;

  /// The items of the game, which are not the season's, with their pictures.
  final Map<String, ({String name, String iconId})> items;

  String enemy(String id) => enemies[id] ?? id;
  String trap(String id) => traps[id] ?? id;

  String gameItem(String id) => items[id]?.name ?? id;

  /// An enemy or a device.
  String unit(String id) => enemies[id] ?? traps[id] ?? id;
}

/// The one search of the season's page, over the parts that are loaded.
final class RaSandSearch {
  RaSandSearch({
    required String query,
    required this.catalogue,
    this.names = const RaSandNames(),
  }) : needle = query.trim().toLowerCase();

  /// Empty when everything matches.
  final String needle;
  final RaSandCatalogue catalogue;
  final RaSandNames names;

  bool get isEmpty => needle.isEmpty;

  bool _has(Iterable<String> texts) =>
      needle.isEmpty ||
      texts.any((text) => raSandPlain(text).toLowerCase().contains(needle));

  Iterable<String> _namesOf(Iterable<String> itemIds) =>
      itemIds.map(catalogue.nameOf);

  /// [matches] by how well the name fits: the same, starting with the search
  /// text, having it, and those found by something else.
  List<T> _ranked<T>(Iterable<T> matches, String Function(T entry) name) {
    final all = matches.toList();
    if (needle.isEmpty) {
      return all;
    }
    int rank(T entry) {
      final text = name(entry).toLowerCase();
      return text == needle
          ? 0
          : text.startsWith(needle)
              ? 1
              : text.contains(needle)
                  ? 2
                  : 3;
    }

    return [
      for (var place = 0; place <= 3; place++)
        for (final entry in all)
          if (rank(entry) == place) entry,
    ];
  }

  /// By kind, in the order of the kinds' filter.
  List<RaSandItem> items() => _ranked(
        [
          for (final type in RaSandItemType.values)
            for (final item in catalogue.items)
              if (item.type == type &&
                  _has([item.name, item.usage, item.obtain, item.inBattle]))
                item,
        ],
        (item) => item.name,
      );

  /// Also by the ingredients and what the dish does.
  List<RaSandFood> dishes() => _ranked(
        catalogue.foods.where(
          (food) => _has([
            catalogue.nameOf(food.itemId),
            for (final variant in food.variants) ...[
              variant.usage,
              variant.inBattle,
            ],
            ..._namesOf({for (final recipe in food.recipes) ...recipe}),
          ]),
        ),
        (food) => catalogue.nameOf(food.itemId),
      );

  /// One entry per building or tactical item, found by any of its levels.
  List<List<RaSandCraft>> crafts() {
    final groups = <String, List<RaSandCraft>>{};
    for (final craft in catalogue.crafts) {
      (groups[craft.group] ??= []).add(craft);
    }
    for (final levels in groups.values) {
      levels.sort((a, b) => a.level.compareTo(b.level));
    }
    return _ranked(
      groups.values.where(
        (levels) => _has([
          for (final craft in levels) ...[
            catalogue.nameOf(craft.itemId),
            catalogue.item(craft.itemId)?.usage ?? '',
            catalogue.item(craft.itemId)?.inBattle ?? '',
            catalogue.tags[craft.tag] ?? '',
            ..._namesOf([
              for (final entry in [...craft.materials, ...craft.upgrade])
                entry.itemId,
            ]),
          ],
        ]),
      ),
      (levels) => catalogue.nameOf(levels.first.itemId),
    );
  }

  List<RaSandAlchemy> smelting() => [
        for (final recipe in catalogue.alchemy)
          if (_has([
            ..._namesOf([
              recipe.itemId,
              for (final entry in recipe.materials) entry.itemId,
            ]),
            recipe.unlock,
          ]))
            recipe,
      ];

  List<RaSandSite> sites(RaSandRegions regions) => _ranked(
        regions.sites.where(
          (site) => _has([
            site.name,
            site.text,
            ..._namesOf(site.rewards),
            ..._namesOf(site.chances),
          ]),
        ),
        (site) => site.name,
      );

  List<RaSandNamed> zones(RaSandRegions regions) => [
        for (final zone in regions.zones)
          if (_has([zone.name])) zone,
      ];

  List<RaSandSiteUpgrade> upgrades(RaSandRegions regions) => [
        for (final upgrade in regions.upgrades)
          if (_has([
            upgrade.name,
            upgrade.effect,
            upgrade.condition,
            upgrade.inBattle,
          ]))
            upgrade,
      ];

  List<RaSandZoneEffect> zoneEffects(RaSandRegions regions) => [
        for (final effect in regions.zoneEffects)
          if (_has([effect.name, effect.effect, effect.zoneName, effect.text]))
            effect,
      ];

  /// Also by the enemies that come and what it gives.
  List<RaSandChallenge> challenges(RaSandRegions regions) => [
        for (final challenge in regions.challenges)
          if (_has([
            challenge.name,
            challenge.text,
            challenge.condition,
            challenge.inBattle,
            if (!isEmpty) ...[
              for (final id in raSandRaidOf(regions, challenge)?.enemies.keys ??
                  const <String>[])
                names.enemy(id),
              for (final reward in challenge.rewards)
                names.gameItem(reward.itemId),
            ],
          ]))
            challenge,
      ];

  /// Also by the name of the wild one.
  List<RaSandRacer> racers() => _ranked(
        catalogue.races.racers.where(
          (racer) => _has([racer.name, names.enemy(racer.wildId)]),
        ),
        (racer) => racer.name,
      );

  List<RaSandRaceTrait> raceTraits() => [
        for (final trait in catalogue.races.traits)
          if (_has([
            trait.text,
            trait.isBorn
                ? catalogue.races.bornName
                : catalogue.races.learnedName,
          ]))
            trait,
      ];

  List<RaSandRaceItem> raceItems() => [
        for (final item in catalogue.races.items)
          if (_has([item.name, item.text])) item,
      ];

  List<RaSandMedal> medals() => [
        for (final medal in catalogue.races.medals)
          if (_has([medal.name, medal.text])) medal,
      ];

  /// By what they do; [className] names a class.
  List<RaSandLogisticsEffect> logistics([
    String Function(String profession)? className,
  ]) =>
      [
        for (final effect in catalogue.logistics.effects)
          if (_has([
            effect.text,
            ...effect.inBattle,
            className?.call(effect.profession) ?? '',
          ]))
            effect,
      ];

  /// The devices with rewards of their own, which have no enemy page.
  List<RaSandBossReward> devices(RaSandRegions regions) => [
        for (final boss in regions.bosses)
          if (!boss.unitId.startsWith('enemy_') &&
              _has([names.trap(boss.unitId), ..._namesOf(boss.rewards)]))
            boss,
      ];

  List<RaSandFoe> foes(RaSandRegions regions) => _ranked(
        raSandFoesOf(catalogue, regions).where(
          (foe) => _has([
            names.enemy(foe.enemyId),
            ..._namesOf([
              for (final drop in foe.drops) drop.itemId,
              ...foe.bossRewards,
              if (foe.livestock case final animal?) animal.itemId,
              if (foe.racer case final racer?) racer.itemId,
            ]),
            for (final type in foe.raidTypes) type.name,
          ]),
        ),
        (foe) => names.enemy(foe.enemyId),
      );

  List<RaSandNumberedRaid> raids(RaSandRegions regions) => [
        for (final entry in raSandRaidsOf(regions))
          if (_has([
            entry.type.name,
            entry.raid.name,
            for (final id in entry.raid.enemies.keys) names.enemy(id),
          ]))
            entry,
      ];

  List<RaSandSeason> seasons(RaSandEvents events) => [
        for (final season in events.seasons)
          if (_has([season.name, season.effect, season.text])) season,
      ];

  List<RaSandWeather> weathers(RaSandEvents events) => [
        for (final weather in events.weathers)
          if (_has([
            weather.name,
            weather.typeName,
            weather.effect,
            weather.text,
            weather.inBattle,
          ]))
            weather,
      ];

  List<RaSandEncounter> encounters(RaSandEvents events) => _ranked(
        events.encounters.where(
          (encounter) => _has([
            encounter.typeName,
            for (final scene in encounter.scenes) ...[
              scene.title,
              scene.text,
              for (final choice in scene.choices) ...[
                choice.title,
                choice.text,
                choice.dispatch?.text ?? '',
                choice.dispatch?.effect ?? '',
              ],
            ],
          ]),
        ),
        (encounter) => encounter.title,
      );

  List<RaSandLastingEffect> effects(RaSandEvents events) => [
        for (final effect in events.effects)
          if (_has([effect.text, effect.inBattle])) effect,
      ];

  List<RaSandTech> techs() => _ranked(
        catalogue.techs.where((tech) => _has([tech.name, tech.effect])),
        (tech) => tech.name,
      );

  List<RaSandMerit> merits() => _ranked(
        catalogue.merits.where((merit) => _has([merit.name, merit.text])),
        (merit) => merit.name,
      );

  List<RaSandGoal> goals(RaSandRift rift) => [
        for (final goal in rift.goals)
          if (_has([goal.title, goal.text])) goal,
      ];

  List<RaSandNamed> sideGoals(RaSandRift rift) => _named(rift.sideGoals);
  List<RaSandNamed> terrains(RaSandRift rift) => _named(rift.terrains);
  List<RaSandNamed> climates(RaSandRift rift) => _named(rift.climates);
  List<RaSandNamed> riftEffects(RaSandRift rift) => _named(rift.effects);

  List<RaSandNamed> _named(List<RaSandNamed> entries) => [
        for (final entry in entries)
          if (_has([entry.name, entry.text])) entry,
      ];

  List<RaSandFixedRift> fixedRifts(RaSandRift rift) => [
        for (final fixed in rift.fixed)
          if (_has([fixed.name, ..._namesOf(fixed.rewards)])) fixed,
      ];

  /// Also by the enemies a faction brings.
  List<RaSandFaction> factions(RaSandRift rift) => [
        for (final faction in rift.factions)
          if (_has([
            faction.name,
            if (!isEmpty) ...faction.replaces.values.map(names.enemy),
          ]))
            faction,
      ];

  List<RaSandTeam> teams(RaSandRift rift) => [
        for (final team in rift.teams)
          if (_has([team.name, ...team.levels, ...team.inBattle])) team,
      ];

  List<RaSandStep> steps(RaSandLadder ladder) => [
        for (final step in ladder.steps)
          if (_has([ladder.name, step.text, ..._namesOf(step.rewards)])) step,
      ];

  /// The items with a price, each with its offers.
  List<(String, List<RaSandOffer>)> goods() {
    final ids = {for (final offer in catalogue.offers) offer.itemId};
    return [
      for (final id in ids)
        if (_has([catalogue.nameOf(id)])) (id, raSandOffersOf(catalogue, id)),
    ];
  }

  /// How many entries of [tab] match; null while its part is not loaded.
  int? count(
    RaSandTab tab, {
    RaSandRegions? regions,
    RaSandEvents? events,
    RaSandRift? rift,
    String Function(String profession)? className,
  }) =>
      switch (tab) {
        RaSandTab.items => items().length,
        RaSandTab.dishes => dishes().length,
        RaSandTab.crafts => crafts().length + smelting().length,
        RaSandTab.techs => techs().length,
        RaSandTab.merits => merits().length,
        RaSandTab.races => racers().length +
            raceTraits().length +
            raceItems().length +
            medals().length,
        RaSandTab.logistics => logistics(className).length,
        RaSandTab.challenges =>
          regions == null ? null : challenges(regions).length,
        RaSandTab.shop => goods().length,
        RaSandTab.sites => regions == null
            ? null
            : sites(regions).length +
                zones(regions).length +
                zoneEffects(regions).length +
                upgrades(regions).length,
        RaSandTab.enemies => regions == null
            ? null
            : foes(regions).length + devices(regions).length,
        RaSandTab.raids => regions == null ? null : raids(regions).length,
        RaSandTab.weather => events == null
            ? null
            : seasons(events).length + weathers(events).length,
        RaSandTab.encounters => events == null
            ? null
            : encounters(events).length + effects(events).length,
        RaSandTab.rift => rift == null
            ? null
            : [
                goals(rift).length,
                sideGoals(rift).length,
                terrains(rift).length,
                climates(rift).length,
                riftEffects(rift).length,
                fixedRifts(rift).length,
                factions(rift).length,
                teams(rift).length,
                for (final ladder in rift.ladders) steps(ladder).length,
              ].fold<int>(0, (sum, count) => sum + count),
      };
}

final _markup = RegExp('<@[^>]*>|</>|</?color[^>]*>');

/// [text] without its colours. Names in angle brackets stay as they are.
String raSandPlain(String text) =>
    text.contains('<') ? text.replaceAll(_markup, '') : text;
