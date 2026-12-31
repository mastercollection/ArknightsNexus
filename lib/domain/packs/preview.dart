import '../item.dart';
import '../operator.dart';
import '../recruit_data.dart';
import '../stage.dart';

/// The shards of the `preview` pack. Each holds one part of every
/// [PreviewContent] and leaves the others empty.
abstract final class PreviewShard {
  static const enemies = 'enemies';
  static const stages = 'stages';
  static const items = 'items';
  static const modules = 'modules';
  static const recruit = 'recruit';

  /// [PreviewContent.terms], for the texts of all the other shards.
  static const terms = 'terms';
  static const devices = 'devices';

  static const all = [
    enemies,
    stages,
    items,
    modules,
    recruit,
    terms,
    devices,
  ];
}

/// What the regions ahead have and this one does not have yet, in the
/// language of the region it comes from. Operators are not here: those the
/// region lacks are in its snapshot, with their modules.
///
/// Nothing of this is in the snapshot's own lists, so no count, search or
/// plan meets it unless a screen loads the pack. A region nobody is ahead of
/// (CN) has no pack.
final class PreviewData {
  const PreviewData({this.bySource = const {}});

  /// By the region code the content was taken from (`en`, `cn`), the first
  /// one to ask first: what an earlier source has is not repeated in a later
  /// one. The key is also what an unreleased badge names; the entries
  /// themselves say nothing of their origin.
  final Map<String, PreviewContent> bySource;

  /// The enemy [enemyId] of the first source that has it.
  EnemyEntry? enemy(String enemyId) => _enemy(enemyId)?.$2;

  /// Where [enemy] has it from: a key of [bySource].
  String? sourceOfEnemy(String enemyId) => _enemy(enemyId)?.$1;

  (String, EnemyEntry)? _enemy(String enemyId) {
    for (final MapEntry(key: source, value: content) in bySource.entries) {
      for (final enemy in content.enemies) {
        if (enemy.enemyId == enemyId) {
          return (source, enemy);
        }
      }
    }
    return null;
  }

  /// The stage [stageId] of the first source that has it, and that source.
  (String, StageSummary)? stage(String stageId) {
    for (final MapEntry(key: source, value: content) in bySource.entries) {
      for (final stage in content.stages) {
        if (stage.stageId == stageId) {
          return (source, stage);
        }
      }
    }
    return null;
  }

  /// The device [id] of the first source that has it, and that source.
  (String, PreviewDevice)? device(String id) {
    for (final MapEntry(key: source, value: content) in bySource.entries) {
      if (content.devices[id] case final device?) {
        return (source, device);
      }
    }
    return null;
  }

  factory PreviewData.fromJson(Map<String, Object?> json) {
    return PreviewData(
      bySource: {
        if (json['sources'] case final Map<Object?, Object?> sources)
          for (final MapEntry(:key, :value) in sources.entries)
            if (key is String && value is Map)
              key: PreviewContent.fromJson(Map<String, Object?>.from(value)),
      },
    );
  }

  /// A source without content is kept: its place says that it was read.
  Map<String, Object?> toJson() => {
        'sources': {
          for (final MapEntry(:key, :value) in bySource.entries)
            key: value.toJson(),
        },
      };
}

/// The game's name of a level's device and its text, which most lack.
typedef PreviewDevice = ({String name, String description});

/// What one region ahead adds.
final class PreviewContent {
  const PreviewContent({
    this.enemies = const [],
    this.stages = const [],
    this.items = const [],
    this.modules = const {},
    this.recruitAdded = const [],
    this.terms = const {},
    this.devices = const {},
  });

  /// Hidden ones ([EnemyEntry.hideInHandbook]) included, as in the snapshot.
  final List<EnemyEntry> enemies;

  /// Their level files are the source region's: `LevelRef.source`.
  final List<StageSummary> stages;

  /// Compared with the region's item table, not with its snapshot: the
  /// generator adds to that the items unreleased operators need, so an item
  /// can be in both. Take the snapshot's and leave the one here out. The
  /// drops and products name the source region's stages and formulas.
  final List<ItemEntry> items;

  /// The new modules of operators the region has, by operator id. The items
  /// of their costs carry the region's own names where it has the item.
  final Map<String, List<OperatorModule>> modules;

  /// The operators recruitment offers there and not here. The region may
  /// lack the operator altogether.
  final List<RecruitPoolEntry> recruitAdded;

  /// Descriptions of the terms (`<$ba.*>`) the texts of this content link,
  /// and those descriptions in turn, by term id, where the region's table
  /// lacks them. The snapshot may have one of them, as with [items].
  final Map<String, String> terms;

  /// By the id a level places them under (`trap_323_shsbox`).
  final Map<String, PreviewDevice> devices;

  factory PreviewContent.fromJson(Map<String, Object?> json) {
    return PreviewContent(
      enemies: _list(json['enemies'], EnemyEntry.fromJson),
      stages: _list(json['stages'], StageSummary.fromJson),
      items: _list(json['items'], ItemEntry.fromJson),
      modules: {
        if (json['modules'] case final Map<Object?, Object?> modules)
          for (final MapEntry(:key, :value) in modules.entries)
            if (key is String) key: _list(value, OperatorModule.fromJson),
      },
      recruitAdded: _list(json['recruitAdded'], RecruitPoolEntry.fromJson),
      terms: {
        if (json['terms'] case final Map<Object?, Object?> terms)
          for (final MapEntry(:key, :value) in terms.entries)
            if (key is String && value is String) key: value,
      },
      devices: {
        if (json['devices'] case final Map<Object?, Object?> devices)
          for (final MapEntry(:key, :value) in devices.entries)
            if ((key, value)
                case (final String id, {'name': final String name}))
              id: (
                name: name,
                description: switch (value) {
                  {'description': final String text} => text,
                  _ => '',
                },
              ),
      },
    );
  }

  /// Only what is not empty.
  Map<String, Object?> toJson() => {
        if (enemies.isNotEmpty)
          'enemies': [for (final entry in enemies) entry.toJson()],
        if (stages.isNotEmpty)
          'stages': [for (final entry in stages) entry.toJson()],
        if (items.isNotEmpty)
          'items': [for (final entry in items) entry.toJson()],
        if (modules.isNotEmpty)
          'modules': {
            for (final MapEntry(:key, :value) in modules.entries)
              key: [for (final entry in value) entry.toJson()],
          },
        if (recruitAdded.isNotEmpty)
          'recruitAdded': [for (final entry in recruitAdded) entry.toJson()],
        if (terms.isNotEmpty) 'terms': terms,
        if (devices.isNotEmpty)
          'devices': {
            for (final MapEntry(:key, :value) in devices.entries)
              key: {
                'name': value.name,
                if (value.description.isNotEmpty)
                  'description': value.description,
              },
          },
      };
}

List<T> _list<T>(
  Object? value,
  T Function(Map<String, Object?> json) convert,
) =>
    [
      if (value is List)
        for (final entry in value)
          if (entry is Map) convert(Map<String, Object?>.from(entry)),
    ];
