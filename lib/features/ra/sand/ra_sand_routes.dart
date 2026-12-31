/// The tabs of the season's page, by their name in `?tab=`.
enum RaSandTab {
  items,
  dishes,
  crafts,
  sites,
  enemies,
  raids,
  challenges,
  weather,
  encounters,
  races,
  logistics,
  techs,
  merits,
  rift,
  shop;

  /// [items] for a name there is no tab for.
  static RaSandTab parse(String? name) => values.firstWhere(
        (tab) => tab.name == name,
        orElse: () => items,
      );
}

const raSandRoot = '/tools/ra/sand';

/// The guide at one of its tabs.
String raSandPath([RaSandTab tab = RaSandTab.items]) =>
    tab == RaSandTab.items ? raSandRoot : '$raSandRoot?tab=${tab.name}';

/// Everything about one item.
String raSandItemPath(String itemId) =>
    '$raSandRoot/items/${Uri.encodeComponent(itemId)}';

/// The map of one site.
String raSandSitePath(String siteId) =>
    '$raSandRoot/sites/${Uri.encodeComponent(siteId)}';

/// What one enemy leaves and where it comes.
String raSandEnemyPath(String enemyId) =>
    '$raSandRoot/enemies/${Uri.encodeComponent(enemyId)}';

/// One encounter with its scenes.
String raSandEncounterPath(String encounterId) =>
    '$raSandRoot/encounters/${Uri.encodeComponent(encounterId)}';
