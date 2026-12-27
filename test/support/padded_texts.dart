/// [table] with a space before and a line break after every text whose key
/// ends in one of [keys], the way the game's tables have it here and there.
Map<String, Object?> withPaddedTexts(
  Map<String, Object?> table,
  Set<String> keys,
) {
  Object? padded(String key, Object? value) => switch (value) {
        final Map<Object?, Object?> map => {
            for (final MapEntry(key: name as String, :value) in map.entries)
              name: padded(name, value),
          },
        final List<Object?> list => [
            for (final entry in list) padded(key, entry),
          ],
        final String text when text.isNotEmpty && keys.any(key.endsWith) =>
          ' $text\n',
        _ => value,
      };
  return padded('', table)! as Map<String, Object?>;
}
