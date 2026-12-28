import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../domain/building_formula.dart';
import '../../domain/item.dart';
import '../../domain/operator.dart';
import '../../domain/packs/operator_forms.dart';
import '../../domain/user_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/plan_cost_service.dart';
import '../../services/user_data_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/resolved_image_provider.dart';
import '../operators/operators_common.dart'
    show
        UnreleasedBadge,
        unreleasedContentDescription,
        unreleasedDescription,
        unreleasedLabel;
import '../shared/app_prefs.dart';
import '../shared/operator_lookup.dart';
import 'plan_ahead.dart';
import 'plan_auto_persist.dart';
import 'plan_cost_reference_sheet.dart';
import 'plan_labels.dart';
import 'plan_materials_grid.dart';
import 'plan_operators.dart';
import 'plan_shortage.dart';
import 'plan_widgets.dart';
import 'plan_totals.dart';

const _autosaveDelay = Duration(milliseconds: 400);
const _toastDuration = Duration(seconds: 3);

/// Operator plan page (`src/pages/plan/[operatorId].vue`) in the redesign
/// layout: current/target elite, level, the skill level all skills share
/// (1-7), a mastery per skill (M1-M3) and module stages on the left, the
/// live cost breakdown on the right (stacked on narrow screens). "Max
/// target" sets every target to the operator's maximum. Another class of an
/// operator ([PlanOperatorDetail.isForm]) has only its masteries and
/// modules here, and a way to the plan of its base operator. Edits autosave
/// after a 400ms debounce; the header pill shows the save state and a
/// failed save also raises a toast with the error message.
class OperatorPlanScreen extends ConsumerStatefulWidget {
  const OperatorPlanScreen({
    required this.operatorId,
    super.key,
  });

  static const routeName = 'operator-plan';

  final String operatorId;

  @override
  ConsumerState<OperatorPlanScreen> createState() => _OperatorPlanScreenState();
}

class _OperatorPlanScreenState extends ConsumerState<OperatorPlanScreen> {
  bool _isLoading = true;
  String _errorMessage = '';
  PlanOperatorDetail? _operator;

  /// Of a form: the operator whose level it shares.
  PlanOperatorDetail? _base;
  final _aheadModules = PlanAheadModules();
  UserPlanOperator? _localPlan;
  Map<String, ItemEntry> _itemsById = const {};
  BuildingFormulaBundle _buildingFormulas = const BuildingFormulaBundle();
  Map<String, ImageProvider> _moduleTypeIcons = const {};
  bool _detailExpandRecipes = false;
  int _loadToken = 0;

  PlanSaveStatus _saveStatus = PlanSaveStatus.idle;
  bool _lastSaveFailed = false;
  String? _toastMessage;
  Timer? _toastTimer;

  late final PlanAutoPersist<UserPlanOperator?> _autoPersist = PlanAutoPersist(
    delay: _autosaveDelay,
    snapshot: () => _buildTrackedPlanSignature(_localPlan),
    enabled: () => !_isLoading && _localPlan != null,
    persist: () async {
      final plan = _localPlan;
      if (plan == null) {
        return null;
      }
      final saved = await _userDataService.saveUserPlanOperator(plan);
      _announceSave();
      return saved;
    },
    applyPersisted: (saved) {
      if (saved != null && mounted) {
        setState(() => _localPlan = saved);
      }
    },
    onPersistingChanged: _handlePersistingChanged,
    onError: (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('plan autosave failed', error, stackTrace);
      _lastSaveFailed = true;
      if (mounted) {
        _showToast('$error');
      }
    },
  );

  /// Captured up front so a flush during [dispose] does not touch `ref`.
  late final UserDataService _userDataService;
  late final ProviderContainer _container;

  /// Tells the pages under this one (the plan page, anything showing the
  /// plan's shortage) that the saved plan changed. Also runs for the flush
  /// on dispose, when `ref` is gone.
  void _announceSave() {
    try {
      _container.read(planSaveRevisionProvider.notifier).state++;
    } on StateError {
      // The app's container is gone too: nobody is left to tell.
    }
  }

  @override
  void initState() {
    super.initState();
    _userDataService = ref.read(userDataServiceProvider);
    _container = ProviderScope.containerOf(context, listen: false);
    Future.microtask(_loadDetailPage);
  }

  @override
  void didUpdateWidget(OperatorPlanScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.operatorId != widget.operatorId) {
      _loadDetailPage();
    }
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    // The Vue page drops a pending debounce on unmount; flushing it instead
    // keeps edits made right before navigating back.
    _autoPersist.dispose(flush: true);
    super.dispose();
  }

  String get _operatorId => widget.operatorId.trim();

  void _handlePersistingChanged(bool persisting) {
    if (!mounted) {
      return;
    }
    if (persisting) {
      _lastSaveFailed = false;
      setState(() => _saveStatus = PlanSaveStatus.saving);
      return;
    }
    setState(() {
      _saveStatus = _lastSaveFailed
          ? PlanSaveStatus.failed
          : _autoPersist.hasPendingSave
              ? PlanSaveStatus.saving
              : PlanSaveStatus.saved;
    });
  }

  void _showToast(String message) {
    _toastTimer?.cancel();
    setState(() => _toastMessage = message);
    _toastTimer = Timer(_toastDuration, _dismissToast);
  }

  void _dismissToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    if (mounted && _toastMessage != null) {
      setState(() => _toastMessage = null);
    }
  }

  Future<void> _loadDetailPage() async {
    final i18n = ref.read(i18nProvider);
    if (_operatorId.isEmpty) {
      setState(() {
        _errorMessage = i18n.t('planPage.detail.notFoundDescription');
        _isLoading = false;
      });
      return;
    }

    final token = ++_loadToken;
    final region = ref.read(regionProvider);
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      // A reload (region switch included) turns the recipe expansion off.
      _detailExpandRecipes = false;
      _saveStatus = PlanSaveStatus.idle;
    });

    try {
      // An edit that still waits for its save would be read over.
      await _autoPersist.flush();
      if (!mounted || token != _loadToken) {
        return;
      }
      final detailFuture = readPlanOperator(_container, region, _operatorId);
      final planFuture = loadUserPlan(_container.read, region);
      final referencesFuture =
          loadPlanReferenceData(ref.read(itemServiceProvider), region);
      // Together: a future that fails while an earlier one is still being
      // awaited would report its error as unhandled.
      await Future.wait<void>([detailFuture, planFuture, referencesFuture]);
      final detail = await detailFuture;
      final plan = await planFuture;
      final references = await referencesFuture;
      final baseId = detail?.baseId;
      final base = baseId == null
          ? null
          : await readPlanOperator(_container, region, baseId);
      if (!mounted || token != _loadToken) {
        return;
      }

      if (detail == null) {
        setState(() {
          _operator = null;
          _localPlan = null;
          _errorMessage = i18n.t('planPage.detail.notFoundDescription');
        });
        _autoPersist.markPersisted('');
        return;
      }

      final costService = ref.read(planCostServiceProvider);
      final stored = costService.resolvePlanOperator(
        detail,
        costService.getPlanByOperatorId(plan, detail.id),
      );
      // What could not be saved stays on the page, to be saved with the next
      // edit.
      final edited = _localPlan;
      final unsaved = edited != null &&
          edited.operatorId == detail.id &&
          !_autoPersist.isSaved;
      setState(() {
        _operator = detail;
        _base = base;
        _localPlan =
            unsaved ? costService.resolvePlanOperator(detail, edited) : stored;
        _itemsById = references.itemsById;
        _buildingFormulas = references.formulas;
      });
      _autoPersist.markPersisted(_buildTrackedPlanSignature(stored));
      await _loadModuleTypeImageSources(detail, token);
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('plan detail load failed', error, stackTrace);
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _operator = null;
        _localPlan = null;
        _itemsById = const {};
        _buildingFormulas = const BuildingFormulaBundle();
        _errorMessage = failureText(ref.read(i18nProvider), error);
      });
      _autoPersist.markPersisted('');
    } finally {
      if (mounted && token == _loadToken) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadModuleTypeImageSources(
    OperatorDetail detail,
    int token,
  ) async {
    final imageService = ref.read(imageCacheServiceProvider);
    final entries = await Future.wait([
      for (final module in _visibleModules(detail))
        () async {
          final typeIcon = module.typeIcon.trim();
          if (typeIcon.isEmpty) {
            return null;
          }
          try {
            final resolved = await imageService.resolve(
              ImageRequest(kind: CachedImageKind.moduleType, id: typeIcon),
            );
            final provider = resolvedImageProvider(resolved);
            return provider == null
                ? null
                : MapEntry(module.uniEquipId, provider);
          } catch (_) {
            return null;
          }
        }(),
    ]);
    if (!mounted || token != _loadToken) {
      return;
    }
    setState(() {
      _moduleTypeIcons =
          Map.fromEntries(entries.whereType<MapEntry<String, ImageProvider>>());
    });
  }

  void _updatePlan(UserPlanOperator Function(UserPlanOperator plan) update) {
    final plan = _localPlan;
    if (plan == null) {
      return;
    }
    setState(() => _localPlan = update(plan));
    _autoPersist.notifyChanged();
    if (_autoPersist.hasPendingSave || _autoPersist.isPersisting) {
      setState(() => _saveStatus = PlanSaveStatus.saving);
    } else if (_saveStatus == PlanSaveStatus.saving) {
      // Edited back to the persisted values: nothing left to save.
      setState(() => _saveStatus = PlanSaveStatus.saved);
    }
  }

  /// Loads again what failed, the packs behind the operator included.
  Future<void> _retry() async {
    await _autoPersist.persistNow();
    if (!mounted) {
      return;
    }
    retryPlanPacks(_container, ref.read(regionProvider));
    await _loadDetailPage();
  }

  /// Takes over what another page saved of this plan while this one lay
  /// under it: the next edit here saves the whole plan. An edit made here
  /// that is not stored yet stays.
  Future<void> _readStoredPlan() async {
    final operator = _operator;
    if (_isLoading || operator == null || !_autoPersist.isSaved) {
      return;
    }
    final token = _loadToken;
    final UserPlan stored;
    try {
      stored = await loadUserPlan(_container.read, ref.read(regionProvider));
    } catch (error, stackTrace) {
      if (mounted) {
        ref
            .read(appLoggerProvider)
            .warning('plan reload failed', error, stackTrace);
      }
      return;
    }
    if (!mounted || token != _loadToken || !_autoPersist.isSaved) {
      return;
    }
    final costService = ref.read(planCostServiceProvider);
    final plan = costService.resolvePlanOperator(
      operator,
      costService.getPlanByOperatorId(stored, operator.id),
    );
    final signature = _buildTrackedPlanSignature(plan);
    if (signature != _buildTrackedPlanSignature(_localPlan)) {
      setState(() => _localPlan = plan);
      _autoPersist.markPersisted(signature);
    }
  }

  /// Opens the plan of another class of this operator in place of this one,
  /// so that going to and fro does not pile up pages of the same plan. An
  /// edit that cannot be saved keeps the page open.
  Future<void> _openRelatedPlan(String operatorId) async {
    await _autoPersist.persistNow();
    if (!mounted ||
        _saveStatus == PlanSaveStatus.failed && !_autoPersist.isSaved) {
      return;
    }
    context.pushReplacement('/plan/$operatorId');
  }

  /// The page of the operator, a form's own for a form.
  Future<void> _openOperator(String operatorId) async {
    await _autoPersist.persistNow();
    if (mounted) {
      await context.push('/operators/${Uri.encodeComponent(operatorId)}');
    }
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/plan');
    }
  }

  String _saveLabel(NexusI18n i18n) => switch (_saveStatus) {
        PlanSaveStatus.idle => i18n.t('rd.plan.saveIdle'),
        PlanSaveStatus.saving => i18n.t('planPage.detail.saving'),
        PlanSaveStatus.saved => i18n.t('rd.plan.saveDone'),
        PlanSaveStatus.failed => i18n.t('rd.plan.saveFailed'),
      };

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    ref.listen(regionProvider, (previous, next) => _loadDetailPage());
    ref.listen(dataRevisionProvider, (previous, next) => _loadDetailPage());
    ref.listen(planSaveRevisionProvider, (previous, next) => _readStoredPlan());

    final compact = context.rdLayout == RdLayout.compact;
    final operator = _operator;
    final plan = _localPlan;
    final ready = _errorMessage.isEmpty &&
        !_isLoading &&
        operator != null &&
        plan != null;

    final header = RdPageHeader(
      title: operator == null
          ? i18n.t('planPage.detail.title')
          : planOperatorName(i18n, operator),
      subtitle: i18n.t('planPage.detail.description'),
      onBack: _goBack,
      backTooltip: i18n.t('rd.plan.backToPlan'),
      actions: [
        if (ready)
          PlanSaveStatusPill(status: _saveStatus, label: _saveLabel(i18n)),
      ],
    );

    final Widget body;
    if (_errorMessage.isNotEmpty) {
      body = RdStatePanel(
        kind: RdStateKind.error,
        layout: RdStateLayout.left,
        title: i18n.t('planPage.detail.errorTitle'),
        detail: _errorMessage,
        action: RdButton(
          label: i18n.t('planPage.actions.retry'),
          onPressed: _retry,
          variant: RdButtonVariant.tonal,
          height: context.rdLayout == RdLayout.compact ? 44 : 40,
        ),
      );
    } else if (!ready) {
      body = _DetailSkeleton(label: i18n.t('rd.plan.loading'));
    } else {
      body = _buildContent(i18n, operator, plan, compact);
    }

    return PlanPageFrame(
      header: header,
      overlay: _toastMessage == null
          ? null
          : PlanErrorToast(
              message: _toastMessage!,
              dismissLabel: i18n.t('rd.plan.dismissAlert'),
              onDismiss: _dismissToast,
            ),
      children: [body],
    );
  }

  Widget _buildContent(
    NexusI18n i18n,
    PlanOperatorDetail operator,
    UserPlanOperator plan,
    bool compact,
  ) {
    final gap = compact ? 12.0 : 14.0;
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final modules = [
      for (final module in _visibleModules(operator))
        if (_aheadModules.shows(
          module,
          plan,
          includeUnreleased: includeUnreleased,
        ))
          module,
    ];
    final mainCards = [
      _buildStateCard(i18n, operator, plan, compact),
      if (operator.skills.isNotEmpty)
        _buildSkillsCard(i18n, operator, plan, compact),
      if (modules.isNotEmpty) _buildModulesCard(i18n, modules, plan, compact),
    ];
    final asideCards = _buildAside(i18n, operator, plan, compact);

    Widget stack(List<Widget> cards) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) SizedBox(height: gap),
              cards[i],
            ],
          ],
        );

    // `flex: 12 1 520px` | `flex: 8 1 340px` with an 18px gap, wrapping.
    return LayoutBuilder(
      builder: (context, constraints) {
        const gutter = 18.0;
        const mainBasis = 520.0;
        const asideBasis = 340.0;
        final width = constraints.maxWidth;
        if (compact || width < mainBasis + asideBasis + gutter) {
          return stack([...mainCards, ...asideCards]);
        }
        final free = width - gutter - mainBasis - asideBasis;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: mainBasis + free * 0.6, child: stack(mainCards)),
            const SizedBox(width: gutter),
            Expanded(child: stack(asideCards)),
          ],
        );
      },
    );
  }

  Widget _buildStateCard(
    NexusI18n i18n,
    PlanOperatorDetail operator,
    UserPlanOperator plan,
    bool compact,
  ) {
    final costService = ref.read(planCostServiceProvider);
    final currentCap =
        costService.getEliteLevelCap(operator, plan.current.elite);
    final targetCap = costService.getEliteLevelCap(operator, plan.target.elite);
    final currentTitle = i18n.t('planPage.detail.currentTitle');
    final targetTitle = i18n.t('planPage.detail.targetTitle');
    final eliteLabel = i18n.t('planPage.detail.elite');
    final levelLabel = i18n.t('planPage.detail.level');

    UserPlanOperatorState withElite(UserPlanOperatorState state, int elite) {
      // watch(() => localPlan.*.elite): clamp the level to the new cap.
      final cap = costService.getEliteLevelCap(operator, elite);
      return state.copyWith(elite: elite, level: math.min(state.level, cap));
    }

    final elitePhases = operator.eliteCaps.length.clamp(1, 3);
    Widget elitePicker({required bool target}) {
      final side = target ? 'target' : 'current';
      return RdSegmented<int>(
        key: Key('plan-$side-elite'),
        segments: [
          // Only the phases the operator has: a 3-star stops at Elite 1.
          for (var elite = 0; elite < elitePhases; elite++)
            RdSegment(
              elite,
              '',
              leading: RdEliteIcon(elite, size: 20, excludeSemantics: true),
              semanticLabel: '$eliteLabel $elite',
              key: Key('plan-$side-elite-$elite'),
            ),
        ],
        selected: target ? plan.target.elite : plan.current.elite,
        height: compact ? 44 : 40,
        semanticLabel: '${target ? targetTitle : currentTitle} $eliteLabel',
        onChanged: (elite) => _updatePlan(
          (plan) => target
              ? plan.copyWith(target: withElite(plan.target, elite))
              : plan.copyWith(current: withElite(plan.current, elite)),
        ),
      );
    }

    Widget levelStepper({required bool target}) {
      final side = target ? 'target' : 'current';
      final sideTitle = target ? targetTitle : currentTitle;
      return PlanLevelStepper(
        inputKey: Key('plan-$side-level'),
        value: target ? plan.target.level : plan.current.level,
        max: target ? targetCap : currentCap,
        fieldLabel: '$sideTitle $levelLabel',
        decreaseLabel: i18n.t('rd.plan.levelDecrease', {'side': sideTitle}),
        increaseLabel: i18n.t('rd.plan.levelIncrease', {'side': sideTitle}),
        onChanged: (level) => _updatePlan(
          (plan) => target
              ? plan.copyWith(target: plan.target.copyWith(level: level))
              : plan.copyWith(current: plan.current.copyWith(level: level)),
        ),
      );
    }

    final Widget comparison;
    if (compact) {
      final shortCurrent = i18n.t('rd.plan.current');
      final shortTarget = i18n.t('rd.plan.target');
      comparison = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _GroupLabel(eliteLabel),
          const SizedBox(height: 8),
          _LabeledRow(
            label: shortCurrent,
            width: 52,
            child: elitePicker(target: false),
          ),
          const SizedBox(height: 8),
          _LabeledRow(
            label: shortTarget,
            width: 52,
            child: elitePicker(target: true),
          ),
          const SizedBox(height: 10),
          _GroupLabel(levelLabel),
          const SizedBox(height: 8),
          _LabeledRow(
            label: shortCurrent,
            width: 52,
            child: levelStepper(target: false),
          ),
          const SizedBox(height: 8),
          _LabeledRow(
            label: shortTarget,
            width: 52,
            child: levelStepper(target: true),
          ),
        ],
      );
    } else {
      comparison = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CompareRow(
            label: '',
            current: _ColumnTitle(currentTitle),
            target: _ColumnTitle(targetTitle),
          ),
          const SizedBox(height: 10),
          _CompareRow(
            label: eliteLabel,
            current: elitePicker(target: false),
            target: elitePicker(target: true),
          ),
          const SizedBox(height: 10),
          _CompareRow(
            label: levelLabel,
            current: levelStepper(target: false),
            target: levelStepper(target: true),
          ),
        ],
      );
    }

    final base = _base ?? operator;
    final stateHeading = operator.isForm
        ? RdHeading(
            i18n.t('rd.plan.form.open', {
              'class': i18n.profession(operator.profession),
            }),
            description: i18n.t('rd.plan.form.shared', {
              'name': base.name,
              'class': i18n.profession(operator.profession),
            }),
            descriptionStyle: RdText.caption,
          )
        : RdHeading(
            i18n.t('planPage.detail.stateTitle'),
            description: i18n.t('planPage.detail.stateDescription'),
            descriptionStyle: RdText.caption,
          );
    final forms = [
      for (final form in ref.watch(operatorFormsProvider).valueOrNull?.forms ??
          const <OperatorForm>[])
        if (form.baseId == operator.id) form.operator,
    ];
    final maxButton = Tooltip(
      message: i18n.t('rd.plan.maxTargetHint'),
      child: RdButton(
        key: const Key('plan-target-max'),
        label: i18n.t('rd.plan.maxTarget'),
        icon: Icons.keyboard_double_arrow_up,
        variant: RdButtonVariant.tonal,
        height: compact ? 44 : 40,
        expand: compact,
        onPressed: () => _updatePlan(
          (plan) => costService.maximizePlanTarget(operator, plan),
        ),
      ),
    );
    final referenceButton = RdIconButton(
      key: const Key('plan-cost-reference'),
      icon: Icons.table_chart_outlined,
      tooltip: i18n.t('rd.plan.reference.title'),
      size: compact ? 44 : 40,
      onPressed: () => showPlanCostReferenceSheet(context),
    );

    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RdPortrait(
                charId: operator.id,
                name: operator.name,
                size: compact ? 60 : 72,
                radius: RdRadii.control,
              ),
              SizedBox(width: compact ? 12 : 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlanStars(
                      rarity: operator.rarity,
                      fontSize: compact ? 10 : 11,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          operator.name,
                          style: TextStyle(
                            fontSize: compact ? 18 : 20,
                            fontWeight: FontWeight.w700,
                            color: RdColors.text,
                          ),
                        ),
                        // The name is the source region's until the
                        // selected region releases the operator.
                        if (operator.unreleasedSource case final source?)
                          UnreleasedBadge(
                            key: const Key('plan-operator-unreleased'),
                            label: unreleasedLabel(i18n, source),
                            tooltip: unreleasedDescription(i18n, source),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${i18n.profession(operator.profession)} / ${operator.branch}',
                      style: TextStyle(
                        fontSize: compact ? 12 : 13,
                        color: RdColors.secondary2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              RdIconButton(
                key: const Key('plan-open-operator'),
                icon: Icons.diamond_outlined,
                tooltip: i18n.t('rd.plan.openOperator'),
                size: compact ? 44 : 40,
                onPressed: () => unawaited(_openOperator(operator.id)),
              ),
            ],
          ),
          SizedBox(height: compact ? 12 : 14),
          RdInset(
            padding: EdgeInsets.all(compact ? 12 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact) ...[
                  stateHeading,
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: maxButton),
                      const SizedBox(width: 8),
                      referenceButton,
                    ],
                  ),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: stateHeading),
                      const SizedBox(width: 12),
                      referenceButton,
                      const SizedBox(width: 8),
                      maxButton,
                    ],
                  ),
                SizedBox(height: compact ? 10 : 12),
                if (operator.isForm)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _PlanLink(
                      key: const Key('plan-open-base'),
                      label: i18n.t('rd.plan.form.openBase', {
                        'name': '${base.name} '
                            '(${i18n.profession(base.profession)})',
                      }),
                      compact: compact,
                      onPressed: () => _openRelatedPlan(operator.baseId!),
                    ),
                  )
                else
                  comparison,
              ],
            ),
          ),
          if (forms.isNotEmpty) ...[
            SizedBox(height: compact ? 10 : 12),
            RdInset(
              key: const Key('plan-forms'),
              padding: EdgeInsets.all(compact ? 12 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(i18n.t('rd.plan.form.others'), style: RdText.caption),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final form in forms)
                        _PlanLink(
                          key: Key('plan-open-form-${form.id}'),
                          label: i18n.t('rd.plan.form.open', {
                            'class': i18n.profession(form.profession),
                          }),
                          compact: compact,
                          onPressed: () => _openRelatedPlan(form.id),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSkillsCard(
    NexusI18n i18n,
    OperatorDetail operator,
    UserPlanOperator plan,
    bool compact,
  ) {
    final costService = ref.read(planCostServiceProvider);
    final currentSkills = costService.readSkillState(operator, plan.current);
    final targetSkills = costService.readSkillState(operator, plan.target);
    final maxLevel = costService.getMaxSkillLevel(operator);
    final levelTitle = i18n.t('rd.plan.skills.level');
    final noneLabel = i18n.t('rd.plan.masteryNone');
    String masteryLabel(int rank) =>
        i18n.t('rd.plan.masteryRank', {'rank': rank});

    void update(
      bool target,
      UserPlanOperatorState Function(UserPlanOperatorState state) change,
    ) {
      _updatePlan(
        (plan) => target
            ? plan.copyWith(target: change(plan.target))
            : plan.copyWith(current: change(plan.current)),
      );
    }

    Widget levelPicker({required bool target}) {
      final side = target ? 'target' : 'current';
      final skills = target ? targetSkills : currentSkills;
      return PlanSkillLevelPicker(
        key: Key('plan-$side-skill-level'),
        chipKeyPrefix: 'plan-$side-skill-level',
        selected: skills.level,
        maxLevel: maxLevel,
        locked: skills.hasMastery,
        semanticLabel: i18n.t(
          target ? 'rd.plan.skills.targetLevel' : 'rd.plan.skills.currentLevel',
        ),
        onChanged: (level) => update(
          target,
          (state) => costService.withSkillLevel(operator, state, level),
        ),
      );
    }

    Widget masteryPicker(int index, {required bool target}) {
      final side = target ? 'target' : 'current';
      final skills = target ? targetSkills : currentSkills;
      final label = i18n.t(
        target
            ? 'rd.plan.skills.targetMastery'
            : 'rd.plan.skills.currentMastery',
      );
      return PlanMasteryPicker(
        key: Key('plan-$side-mastery-$index'),
        chipKeyPrefix: 'plan-$side-mastery-$index',
        selected: skills.masteries[index],
        maxRank: costService.getMaxMastery(operator, index),
        semanticLabel: '${operator.skills[index].name} $label',
        masteryLabel: masteryLabel,
        noneLabel: noneLabel,
        onChanged: (rank) => update(
          target,
          (state) => costService.withSkillMastery(operator, state, index, rank),
        ),
      );
    }

    /// Current above target on phones, label beside the control on PC.
    List<Widget> pair({
      required String currentLabel,
      required String targetLabel,
      required Widget current,
      required Widget target,
    }) {
      if (compact) {
        return [
          _SmallLabel(currentLabel),
          const SizedBox(height: 6),
          current,
          const SizedBox(height: 8),
          _SmallLabel(targetLabel),
          const SizedBox(height: 6),
          target,
        ];
      }
      return [
        _LabeledRow(label: currentLabel, width: 88, child: current),
        const SizedBox(height: 8),
        _LabeledRow(label: targetLabel, width: 88, child: target),
      ];
    }

    Widget blockTitle(String title, {String? eyebrow, required Widget route}) {
      return Row(
        children: [
          if (eyebrow != null && !compact) ...[
            Text(
              eyebrow,
              style: const TextStyle(
                fontSize: 11,
                letterSpacing: 0.88,
                color: RdColors.muted,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 14 : 15,
                fontWeight: FontWeight.w700,
                color: RdColors.text,
              ),
            ),
          ),
          const SizedBox(width: 8),
          route,
        ],
      );
    }

    final masterable = [
      for (var index = 0; index < operator.skills.length; index++)
        if (costService.getMaxMastery(operator, index) > 0) index,
    ];
    final routeFontSize = compact ? 11.0 : 12.0;
    final inset = EdgeInsets.all(compact ? 12 : 14);
    final hint = currentSkills.hasMastery || targetSkills.hasMastery
        ? i18n.t('rd.plan.skills.lockedHint')
        : masterable.isEmpty
            ? i18n.t('rd.plan.skills.noMastery')
            : null;

    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(
            i18n.t('planPage.detail.skillsTitle'),
            // The level all skills share is the base operator's.
            description: isPlanForm(operator)
                ? null
                : i18n.t('rd.plan.skills.description'),
            descriptionStyle: RdText.caption,
          ),
          if (!isPlanForm(operator)) ...[
            SizedBox(height: compact ? 10 : 12),
            RdInset(
              padding: inset,
              radius: RdRadii.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  blockTitle(
                    levelTitle,
                    route: _PlanRoute(
                      from: PlanSkillLevelBadge(
                        level: currentSkills.level,
                        masteryLabel: masteryLabel,
                        fontSize: routeFontSize,
                      ),
                      to: PlanSkillLevelBadge(
                        level: targetSkills.level,
                        masteryLabel: masteryLabel,
                        fontSize: routeFontSize,
                      ),
                      fontSize: routeFontSize,
                    ),
                  ),
                  SizedBox(height: compact ? 8 : 10),
                  ...pair(
                    currentLabel: i18n.t('rd.plan.skills.currentLevel'),
                    targetLabel: i18n.t('rd.plan.skills.targetLevel'),
                    current: levelPicker(target: false),
                    target: levelPicker(target: true),
                  ),
                  if (hint != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      hint,
                      key: const Key('plan-skill-hint'),
                      style:
                          const TextStyle(fontSize: 11, color: RdColors.muted),
                    ),
                  ],
                ],
              ),
            ),
          ],
          for (final index in masterable) ...[
            SizedBox(height: compact ? 10 : 12),
            RdInset(
              padding: inset,
              radius: RdRadii.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  blockTitle(
                    operator.skills[index].name,
                    eyebrow: i18n.t('rd.plan.skillIndex', {'index': index + 1}),
                    route: _PlanRoute(
                      from: PlanMasteryBadge(
                        rank: currentSkills.masteries[index],
                        masteryLabel: masteryLabel,
                        noneLabel: noneLabel,
                        fontSize: routeFontSize,
                      ),
                      to: PlanMasteryBadge(
                        rank: targetSkills.masteries[index],
                        masteryLabel: masteryLabel,
                        noneLabel: noneLabel,
                        fontSize: routeFontSize,
                      ),
                      fontSize: routeFontSize,
                    ),
                  ),
                  SizedBox(height: compact ? 8 : 10),
                  ...pair(
                    currentLabel: i18n.t('rd.plan.skills.currentMastery'),
                    targetLabel: i18n.t('rd.plan.skills.targetMastery'),
                    current: masteryPicker(index, target: false),
                    target: masteryPicker(index, target: true),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildModulesCard(
    NexusI18n i18n,
    List<OperatorModule> modules,
    UserPlanOperator plan,
    bool compact,
  ) {
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(
            i18n.t('planPage.detail.modulesTitle'),
            description: i18n.t('planPage.detail.modulesDescription'),
            descriptionStyle: RdText.caption,
          ),
          for (final module in modules) ...[
            SizedBox(height: compact ? 10 : 12),
            _buildModuleBlock(i18n, module, plan, compact),
          ],
        ],
      ),
    );
  }

  Widget _buildModuleBlock(
    NexusI18n i18n,
    OperatorModule module,
    UserPlanOperator plan,
    bool compact,
  ) {
    final maxStage = module.maxStage;
    final stages = [for (var stage = 0; stage <= maxStage; stage++) stage];
    final locked = i18n.t('planPage.detail.moduleLocked');
    final icon = _moduleTypeIcons[module.uniEquipId];
    final id = module.uniEquipId;
    final typeLabel = module.typeIcon.trim().toUpperCase();
    final currentLabel = i18n.t('planPage.detail.currentModule');
    final targetLabel = i18n.t('planPage.detail.targetModule');

    Widget picker({required bool target}) {
      final side = target ? 'target' : 'current';
      return RdSegmented<int>(
        key: Key('plan-$side-module-$id'),
        segments: [
          for (final stage in stages)
            RdSegment(
              stage,
              stage == 0 ? locked : 'Stage $stage',
              key: Key('plan-$side-module-$id-$stage'),
            ),
        ],
        selected: target
            ? plan.target.module(id)?.targetStage
            : plan.current.module(id)?.currentStage,
        height: compact ? 44 : 40,
        semanticLabel:
            '${module.uniEquipName} ${target ? targetLabel : currentLabel}',
        onChanged: (stage) => _updatePlan(
          (plan) => target
              ? plan.copyWith(
                  target: plan.target.withModuleStage(id, targetStage: stage),
                )
              : plan.copyWith(
                  current: plan.current.withModuleStage(
                    id,
                    currentStage: stage,
                  ),
                ),
        ),
      );
    }

    return RdInset(
      padding: EdgeInsets.all(compact ? 12 : 14),
      radius: RdRadii.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: compact ? 36 : 40,
                  height: compact ? 36 : 40,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: RdColors.surface3,
                    borderRadius: BorderRadius.circular(RdRadii.control),
                    border: Border.all(color: RdColors.hairline),
                  ),
                  child: Image(image: icon, fit: BoxFit.contain),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      module.uniEquipName,
                      style: TextStyle(
                        fontSize: compact ? 14 : 15,
                        fontWeight: FontWeight.w700,
                        color: RdColors.text,
                      ),
                    ),
                    // Name and cost are the source region's.
                    if (module.unreleasedSource case final source?)
                      UnreleasedBadge(
                        key: Key('plan-module-unreleased-$id'),
                        label: unreleasedLabel(i18n, source),
                        tooltip: unreleasedContentDescription(i18n, source),
                      ),
                  ],
                ),
              ),
              if (typeLabel.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: RdColors.accentSoft,
                    borderRadius: BorderRadius.circular(RdRadii.chip),
                  ),
                  child: Text(
                    typeLabel,
                    style: RdText.mono(
                      fontSize: 11,
                      color: RdColors.accentText,
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: compact ? 8 : 10),
          if (compact) ...[
            _SmallLabel(currentLabel),
            const SizedBox(height: 6),
            picker(target: false),
            const SizedBox(height: 8),
            _SmallLabel(targetLabel),
            const SizedBox(height: 6),
            picker(target: true),
          ] else ...[
            _LabeledRow(
              label: currentLabel,
              width: 88,
              child: picker(target: false),
            ),
            const SizedBox(height: 8),
            _LabeledRow(
              label: targetLabel,
              width: 88,
              child: picker(target: true),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildAside(
    NexusI18n i18n,
    OperatorDetail operator,
    UserPlanOperator plan,
    bool compact,
  ) {
    final totals = PlanTotals.single(
      ref.read(planCostServiceProvider),
      operator,
      plan,
      _itemsById,
    );
    final breakdown = totals.breakdown;
    final farming = totals.farming;
    final showExp = totals.showExp;
    final showLmd = totals.showLmd;
    final showOverview = showExp || showLmd;
    final lmdItemId = totals.lmdId;
    final lmdShortage = totals.lmdShortage;
    final expShortage = totals.expRecords.shortage;
    final expLabel = i18n.t('rd.plan.exp');
    final lmdLabel = i18n.t('rd.plan.lmd');
    final issues = planIssueMessages(i18n, breakdown.issues);

    final result = RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(
            i18n.t('planPage.detail.summaryTitle'),
            description: i18n.t('planPage.detail.summaryDescription'),
            descriptionStyle: RdText.caption,
          ),
          if (showOverview) ...[
            SizedBox(height: compact ? 10 : 12),
            RdAutoGrid(
              columns: 2,
              gap: compact ? 8 : 10,
              children: [
                if (showExp)
                  PlanResourceCard(
                    inset: true,
                    label: expLabel,
                    itemId: expItemId,
                    iconId: _itemsById[expItemId]?.iconId,
                    itemName: _itemsById[expItemId]?.name ?? expLabel,
                    value: formatPlanNumber(farming.exp),
                    tint: PlanColors.expTint,
                    linkLabel: i18n.t('rd.plan.itemDetail', {
                      'name': _itemsById[expItemId]?.name ?? expLabel,
                    }),
                    shortageLabel: expShortage > 0
                        ? i18n.t('planPage.summary.shortageOnly', {
                            'shortage': formatPlanNumber(expShortage),
                          })
                        : null,
                    onOpenItem: () => context.push('/items/$expItemId'),
                  ),
                if (showLmd)
                  PlanResourceCard(
                    inset: true,
                    label: lmdLabel,
                    itemId: lmdItemId,
                    iconId: farming.lmdItem?.iconId,
                    itemName: farming.lmdItem?.name ?? lmdLabel,
                    value: formatPlanNumber(farming.lmd),
                    tint: PlanColors.lmdTint,
                    linkLabel: i18n.t('rd.plan.itemDetail', {
                      'name': farming.lmdItem?.name ?? lmdLabel,
                    }),
                    shortageLabel: lmdShortage > 0
                        ? i18n.t('planPage.summary.shortageOnly', {
                            'shortage': formatPlanNumber(lmdShortage),
                          })
                        : null,
                    onOpenItem: () => context.push('/items/$lmdItemId'),
                  ),
              ],
            ),
            if (showExp && totals.expRecords.records.isNotEmpty) ...[
              SizedBox(height: compact ? 10 : 12),
              PlanExpRecordsBlock(
                inset: true,
                records: totals.expRecords,
                i18n: i18n,
                expLabel: expLabel,
                onOpenItem: (itemId) => context.push('/items/$itemId'),
              ),
            ],
            SizedBox(height: compact ? 10 : 12),
            RdInset(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    i18n.t('planPage.summary.farmingTitle'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: RdColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    i18n.t('rd.plan.farming.description'),
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      color: RdColors.secondary2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  PlanFarmingRows(
                    farming: farming,
                    i18n: i18n,
                    expLabel: expLabel,
                    lmdLabel: lmdLabel,
                  ),
                ],
              ),
            ),
          ],
          if (issues.isNotEmpty) ...[
            SizedBox(height: compact ? 10 : 12),
            PlanValidationBox(messages: issues),
          ],
          if (PlanAheadNotice.isNeeded(breakdown.ahead)) ...[
            SizedBox(height: compact ? 10 : 12),
            PlanAheadNotice(
              i18n: i18n,
              ahead: breakdown.ahead,
              sources: planAheadSources([
                PlanCostEntry(detail: operator, plan: plan),
              ]),
              onRetry: _retry,
            ),
          ],
        ],
      ),
    );

    final heading = RdHeading(
      i18n.t('planPage.summary.materialsTitle'),
      description: i18n.t('planPage.summary.materialsDescription'),
      descriptionStyle: RdText.caption,
    );
    final grid = PlanMaterialsGrid(
      materials: breakdown.materials,
      emptyLabel: i18n.t('planPage.detail.noMaterials'),
      itemsById: _itemsById,
      formulas: _buildingFormulas,
      columns: 2,
      expanded: _detailExpandRecipes,
      showShortage: true,
      onToggleExpand: () =>
          setState(() => _detailExpandRecipes = !_detailExpandRecipes),
    );
    final materials = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [heading, const SizedBox(height: 10), grid],
          )
        : RdCard.tile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [heading, const SizedBox(height: 14), grid],
            ),
          );

    return [result, materials];
  }
}

/// Opens the plan of another class of the operator.
class _PlanLink extends StatelessWidget {
  const _PlanLink({
    required this.label,
    required this.compact,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool compact;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return RdButton(
      label: label,
      icon: Icons.arrow_forward,
      variant: RdButtonVariant.tonal,
      height: compact ? 44 : 38,
      onPressed: onPressed,
    );
  }
}

/// `from → to` of a skill level or a mastery.
class _PlanRoute extends StatelessWidget {
  const _PlanRoute({
    required this.from,
    required this.to,
    required this.fontSize,
  });

  final Widget from;
  final Widget to;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        from,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '→',
            style: TextStyle(fontSize: fontSize, color: RdColors.secondary),
          ),
        ),
        to,
      ],
    );
  }
}

/// PC compare grid row: 88px label | current | target.
class _CompareRow extends StatelessWidget {
  const _CompareRow({
    required this.label,
    required this.current,
    required this.target,
  });

  final String label;
  final Widget current;
  final Widget target;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 88,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: RdColors.secondary),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: current),
        const SizedBox(width: 10),
        Expanded(child: target),
      ],
    );
  }
}

class _ColumnTitle extends StatelessWidget {
  const _ColumnTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: RdColors.muted,
      ),
    );
  }
}

/// Fixed-width label column + control.
class _LabeledRow extends StatelessWidget {
  const _LabeledRow({
    required this.label,
    required this.width,
    required this.child,
  });

  final String label;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: width,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: RdColors.muted),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: child),
      ],
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: RdColors.secondary,
      ),
    );
  }
}

class _SmallLabel extends StatelessWidget {
  const _SmallLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 11, color: RdColors.muted),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      container: true,
      child: const RdCard.tile(
        child: RdPulse(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RdSkeleton(height: 20, widthFactor: 0.32),
              SizedBox(height: 14),
              RdSkeleton(
                height: 180,
                radius: RdRadii.card,
                color: RdColors.white5,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `buildTrackedPlanSignature` from the Vue page.
String _buildTrackedPlanSignature(UserPlanOperator? plan) {
  if (plan == null) {
    return '';
  }
  final current = plan.current;
  final target = plan.target;
  return [
    'c:${current.elite}:${current.level}:${current.skillLevels.join(',')}',
    current.modules.map((m) => '${m.moduleId}=${m.currentStage}').join(','),
    't:${target.elite}:${target.level}:${target.skillLevels.join(',')}',
    target.modules.map((m) => '${m.moduleId}=${m.targetStage}').join(','),
  ].join('|');
}

List<OperatorModule> _visibleModules(OperatorDetail detail) =>
    detail.modules.where((module) => module.maxStage > 0).toList();
