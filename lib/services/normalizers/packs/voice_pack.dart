import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/archive.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/voice.dart';
import '../../../raw_models/voice_charword_table.dart';
import '../../../raw_models/voice_skin_table.dart';
import 'archive_pack.dart' show operatorFormsOf, requiredPackTable;

/// The operators' voice lines and voice actors, in the shards of the
/// archive pack; see [OperatorVoices].
const voicePack = VoicePackSpec();

const _charwordTable = 'charword_table.json';
const _skinTable = 'skin_table.json';
const _patchTable = 'char_patch_table.json';

final class VoicePackSpec extends PackSpec<OperatorVoiceShard> {
  const VoicePackSpec();

  @override
  String get id => 'voice';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_charwordTable, _skinTable, _patchTable];

  /// The lines of the operators [region] has not released.
  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, OperatorVoiceShard> normalize(PackInput input) {
    final native = _VoiceTables(input.tables);
    final languages = {...native.words.languages};
    final operators = native.voices();
    for (final MapEntry(key: region, value: source) in input.sources.entries) {
      final ahead = _VoiceTables(source.tables);
      for (final MapEntry(:key, :value)
          in ahead.voices(source: region.value).entries) {
        operators.putIfAbsent(key, () => value);
      }
      // A language keeps the region's own name where it has one.
      for (final MapEntry(:key, :value) in ahead.words.languages.entries) {
        languages.putIfAbsent(key, () => value);
      }
    }

    final shards = {
      for (final shard in operatorPackShards) shard: <String, OperatorVoices>{},
    };
    for (final id in operators.keys.toList()..sort()) {
      shards[operatorPackShardOf(id)]![id] = operators[id]!;
    }
    return {
      for (final MapEntry(:key, :value) in shards.entries)
        key: OperatorVoiceShard(languages: languages, operators: value),
    };
  }

  @override
  Map<String, Object?> encode(OperatorVoiceShard data) => data.toJson();

  @override
  OperatorVoiceShard decode(Map<String, Object?> json) =>
      OperatorVoiceShard.fromJson(json);
}

/// The tables of one region, read for the pack.
final class _VoiceTables {
  _VoiceTables(Map<String, Map<String, Object?>> tables)
      : words =
            RawVoiceTable.fromJson(requiredPackTable(tables, _charwordTable)),
        forms = operatorFormsOf(requiredPackTable(tables, _patchTable)) {
    if (words.lines.isEmpty) {
      throw const ParseFailure(
        'charword_table.json has no line in `charWords`',
        source: _charwordTable,
      );
    }
    for (final skin
        in RawVoiceSkin.table(requiredPackTable(tables, _skinTable))) {
      (skins[skin.voiceId] ??= []).add(skin);
    }
  }

  final RawVoiceTable words;
  final Map<String, Map<String, String>> forms;

  /// The arts and outfits that come with a voice set, by its key.
  final skins = <String, List<RawVoiceSkin>>{};

  Map<String, OperatorVoices> voices({String? source}) {
    final extras = _byOperator(words.extraLines);
    return {
      for (final MapEntry(:key, :value) in _byOperator(words.lines).entries)
        key: OperatorVoices(
          unreleasedSource: source,
          sets: [
            ..._sets(key, value),
            for (final MapEntry(key: wordKey, value: lines)
                in (extras[key] ?? const {}).entries)
              VoiceSet(
                key: '${wordKey}_EX',
                kind: VoiceSetKind.other,
                actors: _cast(key, wordKey),
                lines: _lines(lines),
              ),
          ],
          forms: forms[key] ?? const {},
        ),
    };
  }

  /// [lines] by operator, then by word key.
  static Map<String, Map<String, List<RawVoiceLine>>> _byOperator(
    List<RawVoiceLine> lines,
  ) {
    final byOperator = <String, Map<String, List<RawVoiceLine>>>{};
    for (final line in lines) {
      // The shop assistant and other voices of the game have no operator page.
      if (!line.charId.startsWith('char_') || line.text.trim().isEmpty) {
        continue;
      }
      ((byOperator[line.charId] ??= {})[line.wordKey] ??= []).add(line);
    }
    return byOperator;
  }

  /// Who speaks the set [key]. A dialect is a language of the operator's own
  /// cast whose recordings have another key; every other set has a cast entry
  /// of its own.
  List<VoiceActor> _cast(String charId, String key) => [
        for (final entry in words.casts[key] ?? words.casts[charId] ?? const [])
          if (entry.wordKey == key && entry.names.isNotEmpty)
            VoiceActor(language: entry.language, names: entry.names),
      ];

  List<VoiceSet> _sets(
    String charId,
    Map<String, List<RawVoiceLine>> lineSets,
  ) {
    final standard = _lines(lineSets[charId] ?? const []);
    final sets = [
      for (final MapEntry(:key, :value) in lineSets.entries)
        _set(charId, key, key == charId ? standard : _lines(value), standard),
    ];
    return [
      for (final kind in VoiceSetKind.values)
        for (final set in sets)
          if (set.kind == kind) set,
    ];
  }

  VoiceSet _set(
    String charId,
    String key,
    List<VoiceLine> lines,
    List<VoiceLine> standard,
  ) {
    final ownForms = forms[charId] ?? const <String, String>{};
    final arts = skins[key] ?? const <RawVoiceSkin>[];
    final cast = _cast(charId, key);
    String? formId;
    if (ownForms.containsKey(key)) {
      formId = key;
    }
    for (final art in arts) {
      if (ownForms.containsKey(art.formId)) {
        formId ??= art.formId;
      }
    }
    final VoiceSetKind kind;
    if (key == charId) {
      kind = VoiceSetKind.standard;
    } else if (arts.isNotEmpty) {
      kind = VoiceSetKind.outfit;
    } else if (formId != null) {
      kind = VoiceSetKind.form;
    } else if (!words.casts.containsKey(key) && cast.isNotEmpty) {
      kind = VoiceSetKind.language;
    } else {
      kind = VoiceSetKind.other;
    }
    final same = kind != VoiceSetKind.standard && _sameLines(lines, standard);
    return VoiceSet(
      key: key,
      kind: kind,
      outfits: {
        for (final art in arts)
          if (art.name.isNotEmpty) art.name,
      }.toList(),
      eliteArt: arts.any((art) => art.name.isEmpty),
      formId: formId,
      actors: cast,
      sameLines: same,
      lines: same ? const [] : lines,
    );
  }

  static List<VoiceLine> _lines(List<RawVoiceLine> raw) {
    // By number; the table's order between equal ones.
    final sorted = raw.indexed.toList()
      ..sort((a, b) {
        final byIndex = a.$2.index.compareTo(b.$2.index);
        return byIndex != 0 ? byIndex : a.$1.compareTo(b.$1);
      });
    return [
      for (final (_, line) in sorted)
        VoiceLine(
          title: line.title.trim(),
          text: line.text.trim(),
          unlock:
              OperatorTextUnlock.ofTable(line.unlockType, line.unlockParams),
        ),
    ];
  }

  static bool _sameLines(List<VoiceLine> a, List<VoiceLine> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (!a[i].sameAs(b[i])) {
        return false;
      }
    }
    return true;
  }
}
