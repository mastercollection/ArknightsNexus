import '../data_sources/region_code.dart';

/// A level file to show in the stage view, whether or not a stage of the
/// stage table points at it (a mode's operation, a contract map, a paradox
/// simulation).
final class LevelRef {
  const LevelRef({
    required this.levelId,
    this.code,
    this.title,
    this.difficulty = 'NORMAL',
    this.source,
  });

  /// Upstream level id as a table gives it (`Obt/Main/level_main_01-07`).
  final String levelId;

  /// Short code shown as the page title (`1-7`), when the caller knows one.
  final String? code;

  /// Name shown next to the code, when the caller knows one.
  final String? title;

  /// Whose rules of the level file hold (`NORMAL`, `FOUR_STAR`, ...). Not
  /// part of [key]: every difficulty plays the same file.
  final String difficulty;

  /// The region whose files have the level (content the reader's region does
  /// not have yet); null for the region the reader asks for. Not part of
  /// [key] or [toParam].
  final RegionCode? source;

  /// Lower-cased [levelId]: cache key and file path.
  String get key => levelId.toLowerCase();

  /// [key] with '/' written as '~': one URL path segment.
  String toParam() => key.replaceAll('/', '~');

  /// Null when [param] is not a level id (empty, or it contains `..`, `\`,
  /// `:`, `?`, `#`, `%`, whitespace, or a leading or trailing separator).
  static LevelRef? tryParse(
    String param, {
    String? code,
    String? title,
    String difficulty = 'NORMAL',
    RegionCode? source,
  }) {
    // The id ends up in a download URL: nothing that could leave the
    // levels folder or change the request may pass.
    final levelId = param.replaceAll('~', '/');
    if (levelId.isEmpty ||
        levelId.startsWith('/') ||
        levelId.endsWith('/') ||
        levelId.contains('..') ||
        _forbidden.hasMatch(levelId)) {
      return null;
    }
    return LevelRef(
      levelId: levelId,
      code: code,
      title: title,
      difficulty: difficulty,
      source: source,
    );
  }

  static final _forbidden = RegExp(r'[\\:?#%\s]');

  @override
  bool operator ==(Object other) =>
      other is LevelRef &&
      other.key == key &&
      other.code == code &&
      other.title == title &&
      other.difficulty == difficulty &&
      other.source == source;

  @override
  int get hashCode => Object.hash(key, code, title, difficulty, source);
}
