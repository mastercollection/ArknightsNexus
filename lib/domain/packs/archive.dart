/// How many files the packs with one entry per operator are split into.
const operatorPackShardCount = 16;

final _operatorNumber = RegExp(r'^[a-z]+_(\d+)_');

/// The shard of the `archive` and `voice` packs [charId] is in: `b00` to
/// `b15`, by the number in the id (`char_4080_lin`: 4080 % 16 = 0). The app
/// knows the file of an operator without an index, and a new operator
/// changes one file.
String operatorPackShardOf(String charId) {
  final digits = _operatorNumber.firstMatch(charId)?.group(1);
  final number = digits == null ? 0 : int.tryParse(digits) ?? 0;
  return _shardName(number % operatorPackShardCount);
}

/// Every shard name, in order.
List<String> get operatorPackShards =>
    [for (var i = 0; i < operatorPackShardCount; i++) _shardName(i)];

String _shardName(int number) => 'b${number.toString().padLeft(2, '0')}';

/// What opens a text of an operator in the game.
enum OperatorTextUnlockKind {
  /// Open from the start.
  direct,

  /// At [OperatorTextUnlock.trust] percent.
  trust,

  /// At the promotion [OperatorTextUnlock.elite], level
  /// [OperatorTextUnlock.level].
  promotion,

  /// Once the operator has the form [OperatorTextUnlock.formId] (Amiya).
  form,

  /// A rule this version does not know.
  other,
}

/// The unlock rule of an archive section or a voice line.
final class OperatorTextUnlock {
  const OperatorTextUnlock._(
    this.kind, {
    this.trust = 0,
    this.elite = 0,
    this.level = 0,
    this.formId = '',
  });

  const OperatorTextUnlock.trust(int percent)
      : this._(OperatorTextUnlockKind.trust, trust: percent);

  const OperatorTextUnlock.promotion(int elite, int level)
      : this._(
          OperatorTextUnlockKind.promotion,
          elite: elite,
          level: level,
        );

  const OperatorTextUnlock.form(String formId)
      : this._(OperatorTextUnlockKind.form, formId: formId);

  static const direct = OperatorTextUnlock._(OperatorTextUnlockKind.direct);
  static const other = OperatorTextUnlock._(OperatorTextUnlockKind.other);

  /// The rule of the tables' type name and its parameters (`FAVOR` `[50]`,
  /// `AWAKE` `[2, 1]`, `PATCH` `[char_1001_amiya2]`).
  factory OperatorTextUnlock.ofTable(String type, List<String> params) {
    int number(int index) =>
        index < params.length ? int.tryParse(params[index].trim()) ?? 0 : 0;
    switch (type) {
      case 'DIRECT' || '':
        return direct;
      case 'FAVOR' when number(0) > 0:
        return OperatorTextUnlock.trust(number(0));
      case 'AWAKE' when number(0) > 0:
        return OperatorTextUnlock.promotion(number(0), number(1));
      case 'PATCH' when params.isNotEmpty && params.first.isNotEmpty:
        return OperatorTextUnlock.form(params.first);
    }
    return other;
  }

  final OperatorTextUnlockKind kind;
  final int trust;
  final int elite;
  final int level;
  final String formId;

  /// Null for [direct]; `trust:50`, `elite:2:1`, `form:<id>` or `other`.
  String? toCode() => switch (kind) {
        OperatorTextUnlockKind.direct => null,
        OperatorTextUnlockKind.trust => 'trust:$trust',
        OperatorTextUnlockKind.promotion => 'elite:$elite:$level',
        OperatorTextUnlockKind.form => 'form:$formId',
        OperatorTextUnlockKind.other => 'other',
      };

  factory OperatorTextUnlock.fromCode(Object? code) {
    if (code is! String) {
      return direct;
    }
    final parts = code.split(':');
    int number(int index) =>
        index < parts.length ? int.tryParse(parts[index]) ?? 0 : 0;
    return switch (parts.first) {
      'trust' => OperatorTextUnlock.trust(number(1)),
      'elite' => OperatorTextUnlock.promotion(number(1), number(2)),
      'form' => OperatorTextUnlock.form(parts.skip(1).join(':')),
      _ => other,
    };
  }

  @override
  bool operator ==(Object other) =>
      other is OperatorTextUnlock && other.toCode() == toCode();

  @override
  int get hashCode => toCode().hashCode;

  @override
  String toString() => toCode() ?? 'direct';
}

/// What an archive section is, so the page can lay it out.
enum ArchiveSectionKind {
  /// Labelled facts (code name, race, height): [archiveRowsOf].
  basic,

  /// The labelled marks of the physical exam: [archiveRowsOf].
  exam,

  /// Running text.
  text;

  static ArchiveSectionKind parse(Object? name) {
    for (final kind in values) {
      if (kind.name == name) {
        return kind;
      }
    }
    return text;
  }
}

/// One document of an operator's files.
final class ArchiveSection {
  const ArchiveSection({
    required this.title,
    required this.text,
    this.kind = ArchiveSectionKind.text,
    this.unlock = OperatorTextUnlock.direct,
    this.formId,
  });

  /// The game's own title.
  final String title;
  final String text;
  final ArchiveSectionKind kind;
  final OperatorTextUnlock unlock;

  /// The form the document is about when it is not about the operator's
  /// first one: a key of [OperatorArchive.forms].
  final String? formId;

  factory ArchiveSection.fromJson(Map<String, Object?> json) {
    return ArchiveSection(
      title: json['title'] as String,
      text: json['text'] as String,
      kind: ArchiveSectionKind.parse(json['kind']),
      unlock: OperatorTextUnlock.fromCode(json['unlock']),
      formId: json['form'] as String?,
    );
  }

  Map<String, Object?> toJson() {
    final code = unlock.toCode();
    return {
      'title': title,
      'text': text,
      if (kind != ArchiveSectionKind.text) 'kind': kind.name,
      if (code != null) 'unlock': code,
      if (formId != null) 'form': formId,
    };
  }
}

/// The texts of one operator's files.
final class OperatorArchive {
  const OperatorArchive({
    this.unreleasedSource,
    this.contractUsage = '',
    this.contractDescription = '',
    this.tokenName = '',
    this.tokenDescription = '',
    this.sections = const [],
    this.forms = const {},
    this.modules = const {},
  });

  /// The region whose tables the texts are from, in its language, when the
  /// pack's region has not released the operator.
  final String? unreleasedSource;

  /// The two lines of the recruitment contract.
  final String contractUsage;
  final String contractDescription;

  /// The item that raises the operator's potential.
  final String tokenName;
  final String tokenDescription;

  /// In the game's order.
  final List<ArchiveSection> sections;

  /// Class (`Guard`, as `OperatorDetail.profession`) of each other form the
  /// operator can take, by its id.
  final Map<String, String> forms;

  /// Module stories by `uniEquipId`.
  final Map<String, String> modules;

  factory OperatorArchive.fromJson(Map<String, Object?> json) {
    final contract = json['contract'] as List?;
    final token = json['token'] as List?;
    return OperatorArchive(
      unreleasedSource: json['source'] as String?,
      contractUsage: contract == null ? '' : contract[0] as String,
      contractDescription: contract == null ? '' : contract[1] as String,
      tokenName: token == null ? '' : token[0] as String,
      tokenDescription: token == null ? '' : token[1] as String,
      sections: [
        for (final section in json['sections'] as List? ?? const [])
          ArchiveSection.fromJson(Map<String, Object?>.from(section as Map)),
      ],
      forms: _strings(json['forms']),
      modules: _strings(json['modules']),
    );
  }

  Map<String, Object?> toJson() => {
        if (unreleasedSource != null) 'source': unreleasedSource,
        if (contractUsage.isNotEmpty || contractDescription.isNotEmpty)
          'contract': [contractUsage, contractDescription],
        if (tokenName.isNotEmpty || tokenDescription.isNotEmpty)
          'token': [tokenName, tokenDescription],
        if (sections.isNotEmpty)
          'sections': [for (final section in sections) section.toJson()],
        if (forms.isNotEmpty) 'forms': forms,
        if (modules.isNotEmpty) 'modules': modules,
      };
}

/// One file of the `archive` pack: the operators [operatorPackShardOf] puts
/// in it, by id.
final class OperatorArchiveShard {
  const OperatorArchiveShard({this.operators = const {}});

  final Map<String, OperatorArchive> operators;

  factory OperatorArchiveShard.fromJson(Map<String, Object?> json) {
    return OperatorArchiveShard(
      operators: {
        for (final MapEntry(:key, :value)
            in (json['operators']! as Map).entries)
          key as String:
              OperatorArchive.fromJson(Map<String, Object?>.from(value as Map)),
      },
    );
  }

  Map<String, Object?> toJson() => {
        'operators': {
          for (final MapEntry(:key, :value) in operators.entries)
            key: value.toJson(),
        },
      };
}

/// One labelled fact of a section; [label] is empty for text above the first
/// label.
typedef ArchiveRow = ({String label, String value});

/// `[Race] Feline` (KR, EN) or `【种族】菲林` (CN, JP, TW), after whatever
/// stray blank or backtick the line starts with.
final _labelled = RegExp(r'^[\s`]*(?:\[([^\]]+)\]|【([^】]+)】)\s*(.*)$');

/// The rows of a labelled section: a line that starts with a label in square
/// brackets begins one, and the lines below it that have none belong to its
/// value. Empty when no line has a label: the section is then plain text.
List<ArchiveRow> archiveRowsOf(String text) {
  final rows = <({String label, List<String> value})>[];
  var labelled = false;
  for (final line in text.split('\n')) {
    final match = _labelled.firstMatch(line);
    if (match != null) {
      labelled = true;
      rows.add(
        (
          label: (match.group(1) ?? match.group(2))!.trim(),
          value: [match.group(3)!],
        ),
      );
    } else if (rows.isNotEmpty) {
      rows.last.value.add(line);
    } else if (line.trim().isNotEmpty) {
      rows.add((label: '', value: [line]));
    }
  }
  if (!labelled) {
    return const [];
  }
  return [
    for (final row in rows)
      (label: row.label, value: row.value.join('\n').trim()),
  ];
}

Map<String, String> _strings(Object? json) => {
      for (final MapEntry(:key, :value) in (json as Map? ?? const {}).entries)
        key as String: value as String,
    };
