import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/packs/rogue_guide.dart';
import '../shared/tool_state_persister.dart';
import 'rogue_tool.dart';

/// The collectibles held in the current run of each theme, by theme id.
///
/// Stored as `{"held": {theme: [ids]}}` with the ids cut to what tells them
/// apart, so that every collectible of every theme fits the 32 KB a tool may
/// store.
Map<String, Set<String>> rogueHeldFromJson(Map<String, Object?>? json) {
  final held = json?['held'];
  return {
    if (held is Map)
      for (final MapEntry(key: topicId, value: ids) in held.entries)
        if (topicId is String && ids is List)
          if ({
            for (final id in ids)
              if (id is String && id.isNotEmpty) _longId(topicId, id),
          }
              case final relics when relics.isNotEmpty)
            topicId: relics,
  };
}

Map<String, Object?> rogueHeldToJson(Map<String, Set<String>> held) => {
      'held': {
        for (final topicId in held.keys.toList()..sort())
          if (held[topicId]!.isNotEmpty)
            topicId: [
              for (final id in held[topicId]!) _shortId(topicId, id),
            ]..sort(),
      },
    };

String _prefix(String topicId) => '${topicId}_relic_';

String _shortId(String topicId, String id) => id.startsWith(_prefix(topicId))
    ? id.substring(_prefix(topicId).length)
    // Told from a cut id by its colon, which no id of the game has.
    : ':$id';

String _longId(String topicId, String id) =>
    id.startsWith(':') ? id.substring(1) : '${_prefix(topicId)}$id';

/// The marks of the collectibles tab, saved as they change. Lives as long as
/// a page or sheet shows it.
class RogueRunController extends ChangeNotifier {
  RogueRunController(this._ref) {
    _persister = ToolStatePersister(
      service: _ref.read(userDataServiceProvider),
      toolId: rogueTool.id,
      snapshot: () => rogueHeldToJson(_held),
      onReplaced: () => unawaited(_load()),
      onError: (error, stackTrace) => _ref
          .read(appLoggerProvider)
          .warning('rogue: saving the run failed', error, stackTrace),
    );
    _ref.listen(userDataRevisionProvider, (_, __) => unawaited(_load()));
    unawaited(_load());
  }

  final Ref _ref;
  late final ToolStatePersister _persister;
  var _held = <String, Set<String>>{};
  var _loaded = false;
  var _disposed = false;

  /// False until the stored marks were read; until then nothing changes them.
  bool get isLoaded => _loaded;

  Set<String> heldIn(String topicId) => _held[topicId] ?? const {};

  bool isHeld(String topicId, String relicId) =>
      heldIn(topicId).contains(relicId);

  Future<void> _load() async {
    var held = _held;
    try {
      held = rogueHeldFromJson(await _persister.load());
    } catch (error, stackTrace) {
      if (_disposed) {
        return;
      }
      _ref
          .read(appLoggerProvider)
          .warning('rogue: reading the run failed', error, stackTrace);
    }
    if (_disposed) {
      return;
    }
    _held = held;
    _loaded = true;
    notifyListeners();
  }

  void toggle(String topicId, String relicId) {
    final next = {...heldIn(topicId)};
    if (!next.remove(relicId)) {
      next.add(relicId);
    }
    _set(topicId, next);
  }

  /// Clears the marks of one theme.
  void startNewRun(String topicId) => _set(topicId, const {});

  void _set(String topicId, Set<String> held) {
    if (!_loaded) {
      return;
    }
    _held = {..._held, topicId: held};
    notifyListeners();
    _persister.notifyChanged();
  }

  @override
  void dispose() {
    _disposed = true;
    _persister.dispose();
    super.dispose();
  }
}

final rogueRunProvider = ChangeNotifierProvider.autoDispose<RogueRunController>(
  RogueRunController.new,
);

/// A boss operation held collectibles replace.
typedef RogueBossChange = ({String from, String to, List<RogueRelic> relics});

/// The changes the [held] collectibles of [guide] cause, in the order of the
/// collectibles, each with all that cause it.
List<RogueBossChange> rogueBossChanges(RogueGuide guide, Set<String> held) {
  final changes = <(String, String), List<RogueRelic>>{};
  for (final relic in guide.relics) {
    if (held.contains(relic.id)) {
      for (final swap in relic.swaps) {
        (changes[swap] ??= []).add(relic);
      }
    }
  }
  return [
    for (final MapEntry(key: (from, to), value: relics) in changes.entries)
      (from: from, to: to, relics: relics),
  ];
}
