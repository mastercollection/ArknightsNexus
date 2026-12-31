import '../../domain/operator.dart';
import '../../domain/packs/operator_forms.dart';
import '../shared/operator_search.dart';

/// The fields a list needs of [detail]. The snapshot has them ready for the
/// region's own operators; those of the `operator_forms` pack come as
/// details alone.
OperatorSummary operatorSummaryOf(OperatorDetail detail, {int? releaseOrder}) {
  return OperatorSummary(
    id: detail.id,
    name: detail.name,
    rarity: detail.rarity,
    profession: detail.profession,
    branch: detail.branch,
    teams: detail.teams,
    nations: detail.nations,
    groups: detail.groups,
    baTags: detail.baTags,
    baApplied: detail.baApplied,
    thumbnailHue: detail.thumbnailHue,
    releaseOrder: releaseOrder ?? detail.releaseOrder,
    unreleasedSource: detail.unreleasedSource,
    codename: detail.codename,
    tags: detail.tags,
    facets: detail.facets,
  );
}

/// What the operators list can show besides the region's operators: the
/// further classes of one of them and the operators nobody can obtain. None
/// of them is ever counted.
class OperatorListExtras {
  const OperatorListExtras({
    this.forms = const [],
    this.baseOf = const {},
    this.names = const {},
    this.reserve = const [],
  });

  /// The extras of [data] next to [operators], the region's list.
  factory OperatorListExtras.of(
    OperatorFormsData data,
    List<OperatorSummary> operators,
  ) {
    final known = {for (final operator in operators) operator.id: operator};
    final forms = [
      for (final form in data.forms)
        // A region without the operator has no use for its other class, and
        // an operator the region lists is not listed twice.
        if (known[form.baseId] != null && known[form.operator.id] == null) form,
    ];
    return OperatorListExtras(
      forms: [
        for (final form in forms)
          // The game keeps the release under the operator alone.
          operatorSummaryOf(
            form.operator,
            releaseOrder: known[form.baseId]!.releaseOrder,
          ),
      ],
      baseOf: {for (final form in forms) form.operator.id: form.baseId},
      names: {
        for (final form in forms)
          form.operator.id: OperatorSearchNames.of(form.operator),
        for (final operator in data.reserve)
          operator.id: OperatorSearchNames.of(operator),
      },
      reserve: [
        for (final operator in data.reserve)
          if (known[operator.id] == null) operatorSummaryOf(operator),
      ],
    );
  }

  final List<OperatorSummary> forms;

  /// The operator each of [forms] belongs to, by the id of the form.
  final Map<String, String> baseOf;

  /// Skills and talents of [forms] and [reserve], by id.
  final Map<String, OperatorSearchNames> names;

  /// The operators a player only borrows. Names are not unique: some equal
  /// that of an operator of the region, others appear twice among them.
  final List<OperatorSummary> reserve;

  bool isForm(String operatorId) => baseOf.containsKey(operatorId);

  /// The other classes of [operatorId].
  List<OperatorSummary> formsOf(String operatorId) => [
        for (final form in forms)
          if (baseOf[form.id] == operatorId) form,
      ];

  /// [operators] with each one's other classes right after it.
  List<OperatorSummary> withForms(List<OperatorSummary> operators) =>
      forms.isEmpty
          ? operators
          : [
              for (final operator in operators) ...[
                operator,
                ...formsOf(operator.id),
              ],
            ];
}
