import '../operator.dart';

/// The data of the `operator_forms` pack: operators the snapshot leaves out,
/// because no list, plan or roster counts them as one more operator, and
/// which operators are versions of each other. All of it is the region's
/// own.
final class OperatorFormsData {
  const OperatorFormsData({
    this.forms = const [],
    this.reserve = const [],
    this.versions = const {},
  });

  /// The further forms of an operator (Amiya's), in the game's order.
  final List<OperatorForm> forms;

  /// The operators a player only borrows, such as the reserve operators:
  /// `isNotObtainable` in the character table, summons and devices aside.
  final List<OperatorDetail> reserve;

  /// Every id of the group an operator belongs to, itself included and the
  /// original first, by operator id: Chen's three under each of the three.
  /// Only operators with another version are listed. Forms are not versions.
  final Map<String, List<String>> versions;

  /// The other versions of [operatorId].
  List<String> otherVersionsOf(String operatorId) => [
        for (final id in versions[operatorId] ?? const <String>[])
          if (id != operatorId) id,
      ];

  factory OperatorFormsData.fromJson(Map<String, Object?> json) {
    final versions = <String, List<String>>{};
    // Written once per group.
    for (final group in _maybeList(json['versions'])) {
      final ids = [for (final id in _maybeList(group)) '$id'];
      for (final id in ids) {
        versions[id] = ids;
      }
    }
    return OperatorFormsData(
      forms: [
        for (final form in _maybeList(json['forms']))
          if (form is Map)
            OperatorForm.fromJson(Map<String, Object?>.from(form)),
      ],
      reserve: [
        for (final operator in _maybeList(json['reserve']))
          if (operator is Map)
            OperatorDetail.fromJson(Map<String, Object?>.from(operator)),
      ],
      versions: versions,
    );
  }

  Map<String, Object?> toJson() => {
        if (forms.isNotEmpty)
          'forms': [for (final form in forms) form.toJson()],
        if (reserve.isNotEmpty)
          'reserve': [for (final operator in reserve) operator.toJson()],
        if (versions.isNotEmpty)
          'versions': [
            for (final MapEntry(key: id, value: group) in versions.entries)
              if (group.first == id) group,
          ],
      };
}

/// A further form of an operator: another class with its own skills, stats
/// and modules, which shares the operator's level and elite phase.
final class OperatorForm {
  const OperatorForm({
    required this.operator,
    required this.baseId,
    this.unlockStageIds = const [],
  });

  /// Its id is the form's (`char_1001_amiya2`). The release order is 0 and
  /// there are no base skills: the game has both under [baseId] alone.
  final OperatorDetail operator;

  /// The operator the form belongs to (`char_002_amiya`).
  final String baseId;

  /// The stages to clear before the form can be used.
  final List<String> unlockStageIds;

  factory OperatorForm.fromJson(Map<String, Object?> json) {
    return OperatorForm(
      operator: OperatorDetail.fromJson(
        Map<String, Object?>.from(json['operator']! as Map),
      ),
      baseId: json['baseId']! as String,
      unlockStageIds: [
        for (final id in _maybeList(json['unlockStageIds'])) '$id',
      ],
    );
  }

  Map<String, Object?> toJson() => {
        'operator': operator.toJson(),
        'baseId': baseId,
        if (unlockStageIds.isNotEmpty) 'unlockStageIds': unlockStageIds,
      };
}

List<Object?> _maybeList(Object? value) =>
    value is List ? value : const <Object?>[];
