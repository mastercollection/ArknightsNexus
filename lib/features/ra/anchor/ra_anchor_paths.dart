/// The pages of the guide, in the order of the tab strip.
enum RaAnchorTab {
  items,
  recipes,
  buildings,
  shops,
  animals,
  energy,
  stages,
  plans,
  events;

  /// The first tab for an unknown or missing name.
  static RaAnchorTab parse(String? name) => values.asNameMap()[name] ?? items;
}

const raAnchorPath = '/tools/ra/anchor';

String raAnchorTabPath(RaAnchorTab tab) =>
    tab == RaAnchorTab.items ? raAnchorPath : '$raAnchorPath?tab=${tab.name}';

/// The scenes of the events, narrowed to [query].
String raAnchorScenesPath(String query) =>
    '${raAnchorTabPath(RaAnchorTab.events)}'
    '&$raAnchorQueryParameter=${Uri.encodeQueryComponent(query)}';

const raAnchorQueryParameter = 'q';

String raAnchorItemPath(String itemId) =>
    '$raAnchorPath/item/${Uri.encodeComponent(itemId)}';

String raAnchorStagePath(String stageId) =>
    '$raAnchorPath/stage/${Uri.encodeComponent(stageId)}';

String raAnchorShopPath(String shopId) =>
    '$raAnchorPath/shop/${Uri.encodeComponent(shopId)}';

/// A map on its own page. [stageId] is where it was opened from: some maps
/// belong to several stages.
String raAnchorMapPath(String mapId, {String? stageId}) =>
    '$raAnchorPath/map/${Uri.encodeComponent(mapId)}'
    '${stageId == null ? '' : '?stage=${Uri.encodeQueryComponent(stageId)}'}';
