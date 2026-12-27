import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';

/// The battle term each enemy immunity blocks. Silence and disarming have
/// no term: no operator text links them.
const immunityTerms = {
  'stun': 'ba.stun',
  'sleep': 'ba.sleep',
  'frozen': 'ba.frozen',
  'levitate': 'ba.levitate',
  'feared': 'ba.fear',
  'palsy': 'ba.palsy',
  'attract': 'ba.attract',
  'groundBound': 'ba.groundbind',
};

/// What the app adds to an enemy's immunities: the game's own name of
/// each, and the operators that apply its battle term
/// ([OperatorSummary.baApplied]), whose effect an immune enemy ignores.
/// Operators that only react to the state or protect from it are not
/// listed.
///
/// The stage page and the enemy codex share it; the name is the one the
/// stage page gave it.
class StageImmunityInfo {
  const StageImmunityInfo({this.labels = const {}, this.operators = const {}});

  /// [termNames] by term key for the labels.
  factory StageImmunityInfo.build(
    Map<String, String> termNames,
    List<OperatorSummary> operators,
  ) {
    final labels = <String, String>{};
    final tagged = <String, List<OperatorSummary>>{};
    for (final MapEntry(key: immunity, value: term) in immunityTerms.entries) {
      final name = termNames[term];
      if (name != null) {
        labels[immunity] = name;
      }
      tagged[immunity] = [
        for (final operator in operators)
          if (operator.baApplied.contains(term)) operator,
      ];
    }
    return StageImmunityInfo(labels: labels, operators: tagged);
  }

  final Map<String, String> labels;
  final Map<String, List<OperatorSummary>> operators;

  /// Whether [immunity] has a name to show. The table gains statuses with
  /// the game's updates, and one the app has no name for yet is left out
  /// rather than shown by the name of its field.
  bool names(NexusI18n i18n, String immunity) =>
      labels.containsKey(immunity) || i18n.has('stages.immune.$immunity');

  String label(NexusI18n i18n, String immunity) =>
      labels[immunity] ?? i18n.t('stages.immune.$immunity');
}
