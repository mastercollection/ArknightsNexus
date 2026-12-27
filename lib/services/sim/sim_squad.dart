import 'sim_loadout.dart';

/// A member of the squad. Without a [loadout] of its own it follows the
/// imported account, or stands at its maximum.
class SimMember {
  const SimMember(this.operatorId, {this.loadout});

  final String operatorId;
  final SimLoadout? loadout;

  static SimMember? tryParse(Object? json) {
    final id = json is Map ? json['id'] : null;
    return id is String && id.isNotEmpty
        ? SimMember(id, loadout: SimLoadout.tryParse((json! as Map)['loadout']))
        : null;
  }

  Map<String, Object?> toJson() => {
        'id': operatorId,
        if (loadout != null) 'loadout': loadout!.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      other is SimMember &&
      other.operatorId == operatorId &&
      other.loadout == loadout;

  @override
  int get hashCode => Object.hash(operatorId, loadout);
}

/// The squad: twelve members and a support unit, no operator twice.
class SimSquad {
  const SimSquad({this.members = const [], this.support});

  static const size = 12;

  final List<SimMember> members;
  final SimMember? support;

  Iterable<SimMember> get all => [...members, if (support != null) support!];

  bool contains(String operatorId) =>
      all.any((member) => member.operatorId == operatorId);

  /// The members [operatorIds], in that order; who was in the squad keeps
  /// its loadout.
  SimSquad withMembers(List<String> operatorIds) {
    final known = {for (final member in members) member.operatorId: member};
    final ids = {...operatorIds}..remove(support?.operatorId);
    return SimSquad(
      members: [for (final id in ids.take(size)) known[id] ?? SimMember(id)],
      support: support,
    );
  }

  SimSquad withSupport(String operatorId) => SimSquad(
        members: [
          for (final member in members)
            if (member.operatorId != operatorId) member,
        ],
        support:
            support?.operatorId == operatorId ? support : SimMember(operatorId),
      );

  SimSquad without(String operatorId) => SimSquad(
        members: [
          for (final member in members)
            if (member.operatorId != operatorId) member,
        ],
        support: support?.operatorId == operatorId ? null : support,
      );

  /// Null [loadout] goes back to the default.
  SimSquad withLoadout(String operatorId, SimLoadout? loadout) => mapped(
        (member) => member.operatorId == operatorId
            ? SimMember(operatorId, loadout: loadout)
            : member,
      );

  /// Every member as [change] makes it.
  SimSquad mapped(SimMember Function(SimMember member) change) => SimSquad(
        members: [for (final member in members) change(member)],
        support: support == null ? null : change(support!),
      );

  /// What cannot be read is left out, like members past the twelfth and an
  /// operator that comes twice.
  factory SimSquad.fromJson(Object? json) {
    if (json is! Map) {
      return const SimSquad();
    }
    final members = <String, SimMember>{};
    if (json['members'] case final List<Object?> entries) {
      for (final entry in entries) {
        final member = SimMember.tryParse(entry);
        if (member != null && members.length < size) {
          members.putIfAbsent(member.operatorId, () => member);
        }
      }
    }
    final support = SimMember.tryParse(json['support']);
    return SimSquad(
      members: members.values.toList(),
      support: members.containsKey(support?.operatorId) ? null : support,
    );
  }

  Map<String, Object?> toJson() => {
        'members': [for (final member in members) member.toJson()],
        if (support != null) 'support': support!.toJson(),
      };
}
