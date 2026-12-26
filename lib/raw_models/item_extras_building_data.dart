import 'raw_helpers.dart';

/// The furniture names (`customData.furnitures`) of `building_data.json`,
/// by furniture id.
Map<String, String> rawFurnitureNames(Map<String, Object?> json) {
  final furniture = rawMap(rawMap(json['customData'])['furnitures']);
  return {
    for (final MapEntry(:key, :value) in furniture.entries)
      if (rawString(rawMap(value), 'name').trim() case final name
          when name.isNotEmpty)
        key: name,
  };
}
