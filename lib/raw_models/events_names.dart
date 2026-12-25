import 'raw_helpers.dart';

/// The display names the event packs take from tables they read nothing
/// else of.
class RawEventsNames {
  const RawEventsNames._();

  /// `character_table.json`: operator id to name.
  static Map<String, String> operators(Map<String, Object?> characterTable) {
    return _names(characterTable);
  }

  /// `building_data.json`: furniture id to name.
  static Map<String, String> furniture(Map<String, Object?> buildingData) {
    return _names(rawMap(rawMap(buildingData['customData'])['furnitures']));
  }

  /// `climb_tower_table.json`: tower id, which is also its zone id, to
  /// name.
  static Map<String, String> towers(Map<String, Object?> climbTowerTable) {
    return _names(rawMap(climbTowerTable['towers']));
  }

  static Map<String, String> _names(Map<String, Object?> entries) {
    return {
      for (final MapEntry(:key, :value) in entries.entries)
        if (value is Map)
          if (value['name'] case final String name when name.trim().isNotEmpty)
            key: name.trim(),
    };
  }
}
