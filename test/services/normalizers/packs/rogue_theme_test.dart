import 'package:arknight_nexus/raw_models/rogue_topic_table.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue/rogue_theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RogueTheme theme(List<String> relics) => RogueTheme(
        RawRogueDetail.fromJson({
          'items': {
            for (final name in relics)
              name: {'id': name, 'name': name, 'type': 'RELIC'},
          },
        }),
      );

  test('a short name counts only where the text means a name', () {
    final petals = theme(['花びら', '寅诗壶']);
    // Petals, not the collectible of that name.
    expect(petals.relicsNamedIn('レヴァナントが花びらになった！？'), isEmpty);
    expect(petals.relicsNamedIn('<@ro4.get>花びら</>を獲得'), ['花びら']);
    expect(petals.relicsNamedIn('「花びら」を失う'), ['花びら']);
    // Not marked, but the clause ends at it.
    expect(petals.relicsNamedIn('持有寅诗壶，掷出通宝'), ['寅诗壶']);
  });

  test('a longer name counts anywhere', () {
    expect(
      theme(['三足金雏']).relicsNamedIn('则可以获得三足金雏一只'),
      ['三足金雏'],
    );
  });
}
