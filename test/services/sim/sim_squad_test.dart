import 'dart:convert';

import 'package:arknight_nexus/services/sim/sim_loadout.dart';
import 'package:arknight_nexus/services/sim/sim_squad.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const loadout = SimLoadout(elite: 1, skill: 0, skillLevel: 7);
  List<String> ids(SimSquad squad) =>
      [for (final member in squad.members) member.operatorId];

  test('members keep their loadout when the squad is picked again', () {
    final squad = const SimSquad()
        .withMembers(['a', 'b'])
        .withLoadout('b', loadout)
        .withMembers(['b', 'c']);
    expect(ids(squad), ['b', 'c']);
    expect(squad.members.first.loadout, loadout);
    expect(squad.withLoadout('b', null).members.first.loadout, isNull);
  });

  test('twelve members, and no operator twice', () {
    final squad = const SimSquad()
        .withSupport('s')
        .withMembers(['s', for (var i = 0; i < 20; i++) 'op$i']);
    expect(squad.members, hasLength(12));
    expect(ids(squad), isNot(contains('s')));
    // A member that becomes the support unit leaves its place.
    final moved = squad.withSupport('op0');
    expect(ids(moved), isNot(contains('op0')));
    expect(moved.support!.operatorId, 'op0');
    expect(moved.all, hasLength(12));
    expect(moved.without('op0').support, isNull);
    expect(moved.without('op1').members, hasLength(10));
  });

  test('survives its JSON text', () {
    final squad = const SimSquad()
        .withMembers(['a', 'b'])
        .withSupport('c')
        .withLoadout('a', loadout)
        .withLoadout('c', loadout);
    final read = SimSquad.fromJson(jsonDecode(jsonEncode(squad.toJson())));
    expect(read.members, squad.members);
    expect(read.support, squad.support);
  });

  test('reads what it can of a broken state', () {
    expect(SimSquad.fromJson(null).members, isEmpty);
    expect(SimSquad.fromJson('x').support, isNull);
    final squad = SimSquad.fromJson({
      'members': [
        {'id': 'a', 'loadout': 3},
        {'id': 'a'},
        {'id': 7},
        'b',
        for (var i = 0; i < 20; i++) {'id': 'op$i'},
      ],
      'support': {'id': 'a'},
    });
    expect(ids(squad).take(2), ['a', 'op0']);
    expect(squad.members, hasLength(12));
    expect(squad.members.first.loadout, isNull);
    expect(squad.support, isNull);
  });
}
