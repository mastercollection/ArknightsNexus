/// A level file to show in the stage view, whether or not a stage of the
/// stage table points at it (a mode's operation, a contract map, a paradox
/// simulation).
final class LevelRef {
  const LevelRef({required this.levelId, this.code, this.title});

  /// Upstream level id as a table gives it (`Obt/Main/level_main_01-07`).
  final String levelId;

  /// Short code shown as the page title (`1-7`), when the caller knows one.
  final String? code;

  /// Name shown next to the code, when the caller knows one.
  final String? title;

  /// Lower-cased [levelId]: cache key and file path.
  String get key => throw UnimplementedError();

  /// [key] with '/' written as '~': one URL path segment.
  String toParam() => throw UnimplementedError();

  /// Null when [param] is not a level id (empty, or it contains `..`, `\`,
  /// `:`, `?`, `#`, `%`, whitespace, or a leading or trailing separator).
  static LevelRef? tryParse(String param, {String? code, String? title}) =>
      throw UnimplementedError();

  @override
  bool operator ==(Object other) => throw UnimplementedError();

  @override
  int get hashCode => throw UnimplementedError();
}
