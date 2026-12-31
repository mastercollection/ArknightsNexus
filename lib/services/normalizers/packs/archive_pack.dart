import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/archive.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/archive_handbook_table.dart';
import '../../../raw_models/archive_texts.dart';
import '../operator_normalizer.dart' show humanizeProfession;

/// The operators' files and the stories of their modules, in sixteen
/// shards; see [OperatorArchive].
const archivePack = ArchivePackSpec();

const _handbookTable = 'handbook_info_table.json';
const _characterTable = 'character_table.json';
const _itemTable = 'item_table.json';
const _uniequipTable = 'uniequip_table.json';
const _patchTable = 'char_patch_table.json';

final class ArchivePackSpec extends PackSpec<OperatorArchiveShard> {
  const ArchivePackSpec();

  @override
  String get id => 'archive';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [
        _handbookTable,
        _characterTable,
        _itemTable,
        _uniequipTable,
        _patchTable,
      ];

  /// The files of the operators [region] has not released.
  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, OperatorArchiveShard> normalize(PackInput input) {
    final operators = _archivesOf(input.tables);
    // An operator the region has keeps the region's own texts; of the
    // others each comes from the first source that has it. A source's
    // temporary operators (modules, but no files) stay out.
    for (final MapEntry(key: region, value: source) in input.sources.entries) {
      final borrowed = _archivesOf(source.tables, source: region.value);
      for (final MapEntry(:key, :value) in borrowed.entries) {
        if (value.sections.isNotEmpty) {
          operators.putIfAbsent(key, () => value);
        }
      }
    }

    final shards = {
      for (final shard in operatorPackShards)
        shard: <String, OperatorArchive>{},
    };
    for (final id in operators.keys.toList()..sort()) {
      shards[operatorPackShardOf(id)]![id] = operators[id]!;
    }
    return {
      for (final MapEntry(:key, :value) in shards.entries)
        key: OperatorArchiveShard(operators: value),
    };
  }

  @override
  Map<String, Object?> encode(OperatorArchiveShard data) => data.toJson();

  @override
  OperatorArchiveShard decode(Map<String, Object?> json) =>
      OperatorArchiveShard.fromJson(json);
}

Map<String, OperatorArchive> _archivesOf(
  Map<String, Map<String, Object?>> tables, {
  String? source,
}) {
  Map<String, Object?> table(String name) => requiredPackTable(tables, name);
  final handbook = RawArchiveHandbookTable.fromJson(table(_handbookTable));
  if (handbook.operators.isEmpty) {
    throw const ParseFailure(
      'handbook_info_table.json has no operator in `handbookDict`',
      source: _handbookTable,
    );
  }
  final characters = RawArchiveCharacter.table(table(_characterTable));
  final items = rawArchiveItems(table(_itemTable));
  final forms = operatorFormsOf(table(_patchTable));
  final modules = <String, Map<String, String>>{};
  for (final MapEntry(:key, value: module)
      in rawArchiveModules(table(_uniequipTable)).entries) {
    final story = _clean(module.story);
    if (module.charId.isNotEmpty && story.isNotEmpty) {
      (modules[module.charId] ??= {})[key] = story;
    }
  }

  return {
    for (final id in {...handbook.operators.keys, ...modules.keys})
      id: _archive(
        id,
        source: source,
        sections: handbook.operators[id] ?? const [],
        character: characters[id],
        items: items,
        forms: forms[id] ?? const {},
        modules: modules[id] ?? const {},
      ),
  };
}

OperatorArchive _archive(
  String id, {
  required String? source,
  required List<RawArchiveSection> sections,
  required RawArchiveCharacter? character,
  required Map<String, RawArchiveItem> items,
  required Map<String, String> forms,
  required Map<String, String> modules,
}) {
  final contract = character != null && character.obtainable ? character : null;
  RawArchiveItem? token;
  for (final itemId in contract?.tokenItemIds ?? const <String>[]) {
    token ??= items[itemId];
  }
  return OperatorArchive(
    unreleasedSource: source,
    contractUsage: _clean(contract?.itemUsage ?? ''),
    contractDescription: _clean(contract?.itemDesc ?? ''),
    tokenName: token?.name.trim() ?? '',
    tokenDescription: _clean(token?.description ?? ''),
    sections: [
      for (final (index, section) in sections.indexed)
        if (_clean(section.text) case final text when text.isNotEmpty)
          ArchiveSection(
            title: section.title.trim(),
            text: text,
            kind: _kindOf(sections, index),
            unlock: OperatorTextUnlock.ofTable(
              section.unlockType,
              section.unlockParams,
            ),
            formId: _formOf(id, section, forms),
          ),
    ],
    forms: forms,
    modules: modules,
  );
}

/// The titles have no id and are in the region's language. The first two
/// sections are the basic information and the physical exam in every
/// region, and those of another form of the operator carry the same titles.
ArchiveSectionKind _kindOf(List<RawArchiveSection> sections, int index) {
  if (sections[index].title == sections.first.title) {
    return ArchiveSectionKind.basic;
  }
  if (sections.length > 1 && sections[index].title == sections[1].title) {
    return ArchiveSectionKind.exam;
  }
  return ArchiveSectionKind.text;
}

/// The form [section] is about, when it is about one that is not the
/// operator itself and not about the operator too.
String? _formOf(
  String id,
  RawArchiveSection section,
  Map<String, String> forms,
) {
  if (section.patchIds.isEmpty || section.patchIds.contains(id)) {
    return null;
  }
  final form = section.patchIds.first;
  return forms.containsKey(form) ? form : null;
}

/// [text] without the blank lines around it. The four spaces a paragraph
/// starts with stay.
String _clean(String text) => text
    .replaceAll('\r\n', '\n')
    .replaceFirst(RegExp(r'^(?:[ \t]*\n)+'), '')
    .trimRight();

/// The other forms of the operators in `char_patch_table.json`: operator id
/// to form id to class, named as `OperatorDetail.profession` names it. The
/// voice pack reads them too.
Map<String, Map<String, String>> operatorFormsOf(Map<String, Object?> json) => {
      for (final MapEntry(:key, :value) in rawArchiveForms(json).entries)
        key: {
          for (final MapEntry(key: form, value: profession) in value.entries)
            form: humanizeProfession(profession),
        },
    };

/// [name] of [tables]; a table that is not there is an error, not an empty
/// one.
Map<String, Object?> requiredPackTable(
  Map<String, Map<String, Object?>> tables,
  String name,
) {
  return tables[name] ?? (throw ParseFailure('$name is missing', source: name));
}
