import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/archive.dart';
import '../domain/packs/voice.dart';
import '../i18n/nexus_i18n.dart';
import 'normalizers/packs/archive_pack.dart';
import 'normalizers/packs/voice_pack.dart';
import 'pack_service.dart';

/// The voice of an operator with the names of the languages it is spoken in.
typedef OperatorVoiceData = ({
  OperatorVoices voices,

  /// See [OperatorVoiceShard.languages].
  Map<String, String> languages,
});

/// The story of a module; `unreleasedSource` as in [OperatorArchive].
typedef ModuleStory = ({String text, String? unreleasedSource});

/// Reads an operator's files, voice lines and module stories (packs
/// `archive` and `voice`). Each call loads the one shard the operator is in.
///
/// The packs exist only on the published site, so every method throws
/// `PackUnavailableFailure` where neither the site nor a stored copy can be
/// had. Null means that the pack does not know the operator or the module:
/// it may be older than the snapshot that lists them.
class OperatorArchiveService {
  const OperatorArchiveService(this._packs);

  final PackService _packs;

  Future<OperatorArchive?> archive(RegionCode region, String charId) async {
    final shard = await _packs.load(
      region,
      archivePack,
      shard: operatorPackShardOf(charId),
    );
    return shard.operators[charId];
  }

  Future<OperatorVoiceData?> voices(RegionCode region, String charId) async {
    final shard = await _packs.load(
      region,
      voicePack,
      shard: operatorPackShardOf(charId),
    );
    final voices = shard.operators[charId];
    return voices == null ? null : (voices: voices, languages: shard.languages);
  }

  /// The story of the module [moduleId] of the operator [charId]
  /// (`OperatorModule.charId`).
  Future<ModuleStory?> moduleStory(
    RegionCode region,
    String charId,
    String moduleId,
  ) async {
    final archive = await this.archive(region, charId);
    final text = archive?.modules[moduleId] ?? '';
    return text.isEmpty
        ? null
        : (text: text, unreleasedSource: archive!.unreleasedSource);
  }
}

/// A title before the player's name and the one KR and CN put after it: with
/// the word for Doctor in place of the name they would say it twice.
final _addressedName = RegExp(r'(?:Dr\. ?)?\{@nickname\}(?: 박사|博士)?');
const _name = '{@nickname}';

/// [text] with the player's name where the game puts it: [nickname], or
/// [doctor], the game's word for the player, when there is none.
String addressOperatorText(
  String text, {
  required String nickname,
  required String doctor,
}) {
  final name = nickname.trim();
  return name.isEmpty
      ? text.replaceAll(_addressedName, doctor)
      : text.replaceAll(_name, name);
}

/// A stretch of a text in one style.
typedef OperatorTextRun = ({String text, bool italic});

final _italic = RegExp(r'<i>|</i>|</>');

/// The runs of [text]. The English texts set words in italics with `<i>`;
/// the tables have no other tag here, and any other text in angle brackets
/// is a title the text names (`<Ruby Wing>`) and stays as it is. Two module
/// stories close with a tag of their own: one with `</>`, one with a second
/// `<i>`.
List<OperatorTextRun> operatorTextRuns(String text) {
  final runs = <OperatorTextRun>[];
  var italic = false;
  var start = 0;
  void add(int end) {
    if (end > start) {
      runs.add((text: text.substring(start, end), italic: italic));
    }
  }

  for (final tag in _italic.allMatches(text)) {
    add(tag.start);
    italic = !italic && tag.group(0) == '<i>';
    start = tag.end;
  }
  add(text.length);
  return runs;
}

final operatorArchiveServiceProvider = Provider<OperatorArchiveService>((ref) {
  return OperatorArchiveService(ref.watch(packServiceProvider));
});

/// The files of an operator in the selected region. Loads again with the
/// region and after a sync, which may have seen a newer pack.
final operatorArchiveProvider =
    FutureProvider.autoDispose.family<OperatorArchive?, String>((ref, charId) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(operatorArchiveServiceProvider).archive(region, charId);
});

/// The voice of an operator in the selected region.
final operatorVoicesProvider = FutureProvider.autoDispose
    .family<OperatorVoiceData?, String>((ref, charId) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(operatorArchiveServiceProvider).voices(region, charId);
});

/// The story of a module of an operator in the selected region.
final operatorModuleStoryProvider = FutureProvider.autoDispose
    .family<ModuleStory?, ({String charId, String moduleId})>((ref, module) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref
      .watch(operatorArchiveServiceProvider)
      .moduleStory(region, module.charId, module.moduleId);
});
