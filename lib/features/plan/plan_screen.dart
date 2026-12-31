import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../domain/building_formula.dart';
import '../../domain/item.dart';
import '../../domain/operator.dart';
import '../../domain/user_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_service.dart';
import '../../services/plan_cost_service.dart';
import '../../services/plan_form_modules.dart';
import '../../services/plan_share_code.dart';
import '../../services/share_code.dart';
import '../../services/user_data_service.dart';
import '../../ui/nexus_overlays.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/app_prefs.dart';
import '../shared/operator_favorites.dart';
import '../shared/operator_lookup.dart';
import '../shared/operator_search.dart';
import 'plan_ahead.dart';
import 'plan_auto_persist.dart';
import 'plan_cost_reference_sheet.dart';
import 'plan_edit_saver.dart';
import 'plan_farm_section.dart';
import 'plan_import.dart';
import 'plan_import_sheet.dart';
import 'plan_labels.dart';
import 'plan_materials_grid.dart';
import 'plan_operator_block.dart';
import 'plan_operators.dart';
import 'plan_picker.dart';
import 'plan_picture_sheet.dart';
import 'plan_share_sheet.dart';
import 'plan_shortage.dart';
import 'plan_totals.dart';
import 'plan_widgets.dart';

enum _PlanTab { operators, summary }

/// Whether the plan page shows its operators as tiles that open the operator
/// plan page, instead of blocks edited in place. Kept for the session.
final planTilesProvider = StateProvider<bool>((ref) => false);

/// Plan page (`src/pages/plan/index.vue`) in the redesign layout.
///
/// Two tabs: the plan's operators and the aggregated summary across all of
/// them. An operator opens in place into its steps ([PlanOperatorBlock]);
/// edits save themselves. Selection mode removes several at once, the bulk
/// actions set every operator's target after a confirmation, and favorites
/// offer a one-tap start when the plan is empty. On wide windows the totals
/// stay in view beside the operators.
///
/// `/plan?p=<code>` shows a shared plan before anything is changed.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  static const routeName = 'plan';

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  bool _isLoading = true;
  bool _summaryLoading = false;
  String _errorMessage = '';
  String _summaryErrorMessage = '';
  String _pickerQuery = '';
  _PlanTab _activeTab = _PlanTab.operators;
  bool _selectionMode = false;
  List<String> _pendingRemovalIds = const [];
  List<OperatorSummary> _operators = const [];

  /// Those of the plan and the favorites that the region's list does not
  /// have, but another of its packs does: the forms of an operator.
  Map<String, OperatorSummary> _forms = const {};

  /// Operators of the plan nobody can say anything of, because that pack
  /// could not be loaded.
  List<String> _failedIds = const [];
  List<String> _favoriteOperatorIds = const [];
  List<String> _selectedOperatorIds = const [];
  UserPlan _userPlan = const UserPlan();
  Map<String, ItemEntry> _itemsById = const {};
  BuildingFormulaBundle _buildingFormulas = const BuildingFormulaBundle();

  /// The planned operators' data, in plan order; those not loaded yet are
  /// missing.
  List<OperatorDetail> _summaryDetails = const [];
  bool _summaryExpandRecipes = false;

  /// A bulk action is being saved.
  bool _bulkBusy = false;

  /// Outcome of the last bulk action, shown under its buttons.
  ({String text, bool failed})? _bulkNotice;

  int _loadToken = 0;
  int _summaryToken = 0;
  PlanPickerController? _picker;

  final _aheadModules = PlanAheadModules();

  /// The operators whose steps, and whose "I already have progress", are
  /// open.
  final _expandedIds = <String>{};
  final _progressIds = <String>{};

  String? _toastMessage;
  Timer? _toastTimer;

  /// The code of the link that was opened last, so it is shown once.
  String? _handledCode;

  /// Whether no other page lies over this one.
  bool _wasOnTop = true;

  /// Captured up front so that [dispose] can save without `ref`.
  late final UserDataService _userDataService;
  late final ProviderContainer _container;

  late final PlanEditSaver _saver = PlanEditSaver(
    save: (plan) => _userDataService.saveUserPlanOperator(plan),
    onSaved: () {
      try {
        _container.read(planSaveRevisionProvider.notifier).state++;
      } on StateError {
        // The app is closing: nobody is left to tell.
      }
    },
    onError: (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('plan autosave failed', error, stackTrace);
      _showToast(
        ref
            .read(i18nProvider)
            .t('rd.plan.edit.saveFailed', {'error': '$error'}),
      );
    },
  );

  @override
  void initState() {
    super.initState();
    _userDataService = ref.read(userDataServiceProvider);
    _container = ProviderScope.containerOf(context, listen: false);
    Future.microtask(_loadPlanOperators);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The item and operator pages opened from here change owned counts
    // without telling anyone.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_wasOnTop && !_isLoading) {
      Future.microtask(_reloadItems);
    }
    _wasOnTop = onTop;
    _openSharedPlan();
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _saver.dispose();
    super.dispose();
  }

  void _showToast(String message) {
    if (!mounted) {
      return;
    }
    _toastTimer?.cancel();
    setState(() => _toastMessage = message);
    _toastTimer = Timer(const Duration(seconds: 6), _dismissToast);
  }

  void _dismissToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    if (mounted && _toastMessage != null) {
      setState(() => _toastMessage = null);
    }
  }

  RegionCode get _region => ref.read(regionProvider);

  /// Looks up those of [ids] the region's list ([operators]) does not have.
  /// An id without data anywhere is in neither of the two.
  Future<({Map<String, OperatorSummary> forms, List<String> failed})>
      _lookUpForms(
    RegionCode region,
    List<OperatorSummary> operators,
    Iterable<String> ids,
  ) async {
    final known = {for (final operator in operators) operator.id};
    final result = await readPlanOperators(
      _container,
      region,
      {...ids}.difference(known),
    );
    return (
      forms: {
        for (final detail in result.details)
          detail.id: planOperatorSummary(detail),
      },
      failed: result.failed,
    );
  }

  bool _isKnown(String id) =>
      _forms.containsKey(id) || _operators.any((operator) => operator.id == id);

  /// Loads the packs that failed again, and what hangs on them.
  void _retryPacks() {
    retryPlanPacks(_container, _region);
    _loadPlanOperators();
  }

  /// Loads favorites, operators, the saved plan and item references. A region
  /// switch or data refresh lands here too: it closes the picker and turns
  /// the "expand crafting formulas" toggle off.
  Future<void> _loadPlanOperators() async {
    final token = ++_loadToken;
    final region = _region;
    _closePicker();
    await _saver.flush();
    if (!mounted || token != _loadToken) {
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _pickerQuery = '';
      _summaryExpandRecipes = false;
      _bulkNotice = null;
    });

    try {
      final favoritesFuture = ref.read(operatorFavoritesProvider.future);
      final operatorsFuture = ref
          .read(operatorServiceProvider)
          .listOperators(OperatorQuery(region: region));
      final planFuture = loadUserPlan(_container.read, region);
      final referenceFuture =
          loadPlanReferenceData(ref.read(itemServiceProvider), region);

      // Together: a future that fails while an earlier one is still being
      // awaited would report its error as unhandled.
      await Future.wait<void>([
        favoritesFuture,
        operatorsFuture,
        planFuture,
        referenceFuture,
      ]);
      final favoriteIds = await favoritesFuture;
      final operatorList = await operatorsFuture;
      final plan = await planFuture;
      final references = await referenceFuture;
      final forms = await _lookUpForms(
        region,
        operatorList,
        [...plan.selectedOperatorIds, ...favoriteIds],
      );
      if (!mounted || token != _loadToken) {
        return;
      }

      setState(() {
        _operators = operatorList;
        _forms = forms.forms;
        _failedIds =
            plan.selectedOperatorIds.where(forms.failed.contains).toList();
        _summaryDetails = const [];
        _userPlan = _saver.overlay(plan);
        _itemsById = references.itemsById;
        _buildingFormulas = references.formulas;
        _selectedOperatorIds =
            plan.selectedOperatorIds.where(_isKnown).toList();
        _favoriteOperatorIds = favoriteIds.where(_isKnown).toList();
      });
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('plan load failed', error, stackTrace);
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _operators = const [];
        _forms = const {};
        _failedIds = const [];
        _favoriteOperatorIds = const [];
        _selectedOperatorIds = const [];
        _itemsById = const {};
        _buildingFormulas = const BuildingFormulaBundle();
        _userPlan = const UserPlan();
        _errorMessage = failureText(ref.read(i18nProvider), error);
      });
    } finally {
      if (mounted && token == _loadToken) {
        setState(() => _isLoading = false);
      }
    }
    if (mounted && token == _loadToken) {
      _onSelectionChanged();
      _openSharedPlan();
    }
  }

  /// Loads the data of the planned operators that have none yet.
  void _onSelectionChanged() {
    if (mounted) {
      _loadSummaryEntries();
    }
  }

  /// Reads the inventory again, without a loading state.
  Future<void> _reloadItems() async {
    final token = _loadToken;
    try {
      final references =
          await loadPlanReferenceData(ref.read(itemServiceProvider), _region);
      if (mounted && token == _loadToken) {
        setState(() => _itemsById = references.itemsById);
      }
    } catch (error, stackTrace) {
      if (mounted) {
        ref
            .read(appLoggerProvider)
            .warning('plan item reload failed', error, stackTrace);
      }
    }
  }

  Future<void> _loadSummaryEntries() async {
    final token = ++_summaryToken;
    final ids = _selectedOperatorIds;
    final loaded = {for (final detail in _summaryDetails) detail.id: detail};
    final missing = ids.where((id) => !loaded.containsKey(id)).toList();
    if (missing.isEmpty) {
      setState(() {
        final ordered = [for (final id in ids) loaded[id]!];
        // The same list while nothing changed: the totals hang on it.
        if (!listEquals(ordered, _summaryDetails)) {
          _summaryDetails = ordered;
        }
        _summaryErrorMessage = '';
        _summaryLoading = false;
      });
      return;
    }

    setState(() {
      _summaryLoading = true;
      _summaryErrorMessage = '';
    });

    final region = _region;
    try {
      final details = await Future.wait([
        for (final id in missing) readPlanOperator(_container, region, id),
      ]);
      if (!mounted || token != _summaryToken) {
        return;
      }
      for (final detail in details.whereType<OperatorDetail>()) {
        loaded[detail.id] = detail;
      }
      setState(() {
        _summaryDetails = [
          for (final id in ids)
            if (loaded[id] case final detail?) detail,
        ];
      });
    } catch (error) {
      if (!mounted || token != _summaryToken) {
        return;
      }
      setState(() {
        _summaryDetails = const [];
        _summaryErrorMessage = failureText(ref.read(i18nProvider), error);
      });
    } finally {
      if (mounted && token == _summaryToken) {
        setState(() => _summaryLoading = false);
      }
    }
  }

  /// [detail] untrained and with the default target or, when the imported
  /// game account has the operator, with its state there.
  UserPlanOperator _startOf(OperatorDetail detail, AccountProfile? account) {
    final costService = ref.read(planCostServiceProvider);
    final start = costService.createDefaultPlanOperator(detail);
    final owned = account?.operator(detail.id);
    return owned == null
        ? start
        : costService.raiseTargetToCurrent(
            detail,
            applyAccountOperator(start, owned),
          );
  }

  /// The imported game account; none when it cannot be read.
  Future<AccountProfile?> _readAccount() async {
    try {
      return await ref.read(accountProfileProvider.future);
    } catch (_) {
      return null;
    }
  }

  /// Takes an edit of an operator's block: shown at once, saved in a moment.
  void _updatePlan(UserPlanOperator plan) {
    setState(() {
      _userPlan = _withPlan(_userPlan, plan);
      _bulkNotice = null;
    });
    _saver.put(plan);
  }

  UserPlan _withPlan(UserPlan userPlan, UserPlanOperator plan) => UserPlan(
        selectedOperatorIds: userPlan.selectedOperatorIds,
        operators: [
          for (final entry in userPlan.operators)
            if (entry.operatorId != plan.operatorId) entry,
          plan,
        ],
      );

  Future<void> _addOperator(String operatorId) async {
    if (_selectedOperatorIds.contains(operatorId)) {
      return;
    }
    final region = _region;
    final account = await _readAccount();
    if (!mounted) {
      return;
    }
    // An operator the account has starts from what it has there.
    final detail = account?.operator(operatorId) == null
        ? null
        : await readPlanOperator(_container, region, operatorId);
    final forms = await _lookUpForms(region, _operators, [operatorId]);
    if (!mounted) {
      return;
    }
    // On top of what is stored: the plan may hold operators this region does
    // not have.
    UserPlanOperator? start;
    if (detail == null) {
      final stored = await _userDataService.getUserPlan();
      await _userDataService
          .saveUserPlanSelection([...stored.selectedOperatorIds, operatorId]);
    } else {
      start = await _userDataService
          .saveUserPlanOperator(_startOf(detail, account));
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _forms = {..._forms, ...forms.forms};
      _selectedOperatorIds = {..._selectedOperatorIds, operatorId}.toList();
      if (start != null) {
        _userPlan = _withPlan(_userPlan, start);
      }
      _expandedIds
        ..clear()
        ..add(operatorId);
      _bulkNotice = null;
    });
    ref.invalidate(planShortageOfProvider);
    _picker?.refresh();
    _onSelectionChanged();
  }

  Future<void> _removeOperator(String operatorId) async {
    await _saver.discard([operatorId]);
    if (!mounted) {
      return;
    }
    await ref.read(userDataServiceProvider).removeUserPlanOperator(operatorId);
    if (!mounted) {
      return;
    }
    setState(() {
      _selectedOperatorIds =
          _selectedOperatorIds.where((id) => id != operatorId).toList();
      _userPlan = UserPlan(
        selectedOperatorIds: [..._selectedOperatorIds],
        operators: _userPlan.operators
            .where((plan) => plan.operatorId != operatorId)
            .toList(),
      );
      _summaryDetails =
          _summaryDetails.where((detail) => detail.id != operatorId).toList();
      _bulkNotice = null;
    });
    ref.invalidate(planShortageOfProvider);
  }

  /// Sets the target of every operator in the plan with [change], after the
  /// user confirmed [title] and [message]. Operators whose target is
  /// already what [change] gives are not saved again.
  Future<void> _applyToAll({
    required String title,
    required String message,
    required UserPlanOperator Function(
      PlanCostService costService,
      OperatorDetail detail,
      UserPlanOperator plan,
    ) change,
  }) async {
    if (_bulkBusy || _selectedOperatorIds.isEmpty) {
      return;
    }
    final i18n = ref.read(i18nProvider);
    final confirmed = await showPlanConfirm(
      context: context,
      title: title,
      message: message,
      confirmText: i18n.t('rd.plan.bulk.apply'),
      cancelText: i18n.t('rd.plan.bulk.cancel'),
    );
    if (!confirmed || !mounted) {
      return;
    }

    final token = _loadToken;
    setState(() {
      _bulkBusy = true;
      _bulkNotice = null;
    });
    await _saver.flush();
    if (!mounted) {
      return;
    }
    final region = _region;
    final costService = ref.read(planCostServiceProvider);
    final userData = ref.read(userDataServiceProvider);
    var changed = 0;
    String? failure;
    try {
      final details = await Future.wait([
        for (final id in _selectedOperatorIds)
          readPlanOperator(_container, region, id),
      ]);
      // What is stored now, not what this page loaded: an operator's page
      // may have saved since.
      final stored = await loadUserPlan(_container.read, region);
      final plans = <UserPlanOperator>[];
      for (final detail in details.whereType<OperatorDetail>()) {
        final saved = costService.getPlanByOperatorId(stored, detail.id);
        final before = costService.resolvePlanOperator(detail, saved);
        final after = change(costService, detail, before);
        // Also for an operator nothing was saved for yet: its defaults may
        // already be what the action gives (a 2-star's only phase).
        if (jsonEncode(before.toJson()) == jsonEncode(after.toJson())) {
          continue;
        }
        plans.add(after);
      }
      await userData.saveUserPlanOperators(plans);
      changed = plans.length;
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('plan bulk action failed', error, stackTrace);
      failure = '$error';
    }

    ref.invalidate(planShortageOfProvider);
    if (!mounted) {
      return;
    }
    if (token == _loadToken) {
      await _reloadUserPlan();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _bulkBusy = false;
      _bulkNotice = failure != null
          ? (
              text: i18n.t('rd.plan.bulk.failed', {'error': failure}),
              failed: true,
            )
          : (
              text: changed == 0
                  ? i18n.t('rd.plan.bulk.unchanged')
                  : i18n.t('rd.plan.bulk.done', {'count': changed}),
              failed: false,
            );
    });
  }

  /// Reads the saved plan again (after a bulk action, or a save of the
  /// operator plan page on top of this one).
  Future<void> _reloadUserPlan() async {
    final token = _loadToken;
    try {
      final plan = await loadUserPlan(_container.read, _region);
      final forms = await _lookUpForms(
        _region,
        _operators,
        plan.selectedOperatorIds.where((id) => !_isKnown(id)),
      );
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _userPlan = _saver.overlay(plan);
        _forms = {..._forms, ...forms.forms};
        _failedIds = forms.failed;
        _selectedOperatorIds =
            plan.selectedOperatorIds.where(_isKnown).toList();
      });
      _onSelectionChanged();
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('plan reload failed', error, stackTrace);
    }
  }

  void _confirmPromoteAll() {
    final i18n = ref.read(i18nProvider);
    _applyToAll(
      title: i18n.t('rd.plan.bulk.elite2Title'),
      message: i18n.t('rd.plan.bulk.elite2Message', {
        'count': _selectedOperatorIds.length,
      }),
      change: (costService, detail, plan) =>
          costService.setPlanTargetLevel(detail, plan, elite: 2, level: 60),
    );
  }

  void _confirmMaxAll() {
    final i18n = ref.read(i18nProvider);
    _applyToAll(
      title: i18n.t('rd.plan.bulk.maxTitle'),
      message: i18n.t('rd.plan.bulk.maxMessage', {
        'count': _selectedOperatorIds.length,
      }),
      change: (costService, detail, plan) =>
          costService.maximizePlanTarget(detail, plan),
    );
  }

  /// The confirm button of selection mode: no-op while nothing is marked.
  Future<void> _removeSelectedOperators() async {
    if (_pendingRemovalIds.isEmpty) {
      return;
    }
    for (final operatorId in [..._pendingRemovalIds]) {
      await _removeOperator(operatorId);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _selectionMode = false;
      _pendingRemovalIds = const [];
    });
    _onSelectionChanged();
  }

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      _pendingRemovalIds = const [];
      _bulkNotice = null;
    });
  }

  void _togglePendingRemoval(String operatorId) {
    if (!_selectionMode) {
      return;
    }
    setState(() {
      _pendingRemovalIds = _pendingRemovalIds.contains(operatorId)
          ? _pendingRemovalIds.where((id) => id != operatorId).toList()
          : [..._pendingRemovalIds, operatorId];
    });
  }

  Future<void> _openOperatorPlan(String operatorId) async {
    if (_selectionMode) {
      _togglePendingRemoval(operatorId);
      return;
    }
    if (_bulkNotice != null) {
      setState(() => _bulkNotice = null);
    }
    // The operator page reads the stored plan.
    await _saver.flush();
    if (mounted) {
      unawaited(context.push('/plan/$operatorId'));
    }
  }

  void _toggle(Set<String> ids, String operatorId) {
    setState(() {
      if (!ids.remove(operatorId)) {
        ids.add(operatorId);
      }
    });
  }

  Future<void> _openShareSheet() async {
    final costService = ref.read(planCostServiceProvider);
    final loaded = {for (final detail in _summaryDetails) detail.id};
    final failedCount = _failedIds.length +
        _selectedOperatorIds.where((id) => !loaded.contains(id)).length;
    final totals = _summaryTotals();
    final pasted = await showPlanShareSheet(
      context,
      incomplete: failedCount > 0,
      // A picture says who is missing in it, once that is known.
      onPicture: totals == null || _summaryLoading
          ? null
          : () => showPlanPictureSheet(
                context,
                region: _region,
                totals: totals,
                itemsById: _itemsById,
                failedCount: failedCount,
              ),
      entries: [
        for (final entry in totals?.entries ?? const <PlanCostEntry>[])
          PlanShareEntry.of(costService, entry.detail, entry.plan),
      ],
    );
    if (pasted != null && mounted) {
      await _previewSharedPlan(pasted);
    }
  }

  /// Shows the plan of a `/plan?p=<code>` link, once the page is loaded, and
  /// takes the code out of the address when that is over.
  void _openSharedPlan() {
    final code = GoRouterState.of(context)
        .uri
        .queryParameters[planShareParameter]
        ?.trim();
    if (code == null) {
      _handledCode = null;
      return;
    }
    if (_isLoading || _errorMessage.isNotEmpty || code == _handledCode) {
      return;
    }
    _handledCode = code;
    Future.microtask(() async {
      if (!mounted) {
        return;
      }
      try {
        await _previewSharedPlan(decodePlanShareCode(code));
      } on ShareCodeException catch (error) {
        _showToast(planShareErrorText(ref.read(i18nProvider), error.error));
      }
      if (mounted &&
          GoRouterState.of(context)
                  .uri
                  .queryParameters[planShareParameter]
                  ?.trim() ==
              code) {
        context.replace('/plan');
      }
    });
  }

  Future<void> _previewSharedPlan(List<PlanShareEntry> shared) async {
    final i18n = ref.read(i18nProvider);
    final costService = ref.read(planCostServiceProvider);
    final region = _region;
    try {
      retryPlanPacks(_container, region);
      final entries = await _withFormEntries(shared, region);
      final operators = await readPlanOperators(
        _container,
        region,
        {for (final entry in entries) entry.operatorId},
      );
      if (!mounted) {
        return;
      }
      final import = PlanImport.of(
        costService,
        entries: entries,
        details: {
          for (final detail in operators.details) detail.id: detail,
        },
        failedOperators: operators.failed.length,
        plannedIds: [..._selectedOperatorIds, ..._failedIds],
      );
      final mode = await showPlanImportSheet(
        context,
        import: import,
        hasPlan: _selectedOperatorIds.isNotEmpty,
      );
      if (mode == null || !mounted) {
        return;
      }
      await _applyImport(import, mode);
      if (mounted) {
        showNexusMessage(
          context,
          i18n.t('rd.plan.import.done', {'count': import.rows.length}),
          type: NexusMessageType.success,
        );
      }
    } catch (error, stackTrace) {
      if (!mounted) {
        return;
      }
      ref
          .read(appLoggerProvider)
          .warning('plan import failed', error, stackTrace);
      _showToast(i18n.t('rd.plan.import.failed', {'error': '$error'}));
    }
  }

  /// [entries] with those of the forms whose modules an old code has under
  /// their base operator. Without the pack they stay there, and in the plan.
  Future<List<PlanShareEntry>> _withFormEntries(
    List<PlanShareEntry> entries,
    RegionCode region,
  ) async {
    try {
      final forms =
          await _container.read(operatorFormsOfProvider(region).future);
      return splitFormModules(entries, forms.forms);
    } catch (_) {
      return entries;
    }
  }

  Future<void> _applyImport(PlanImport import, PlanImportMode mode) async {
    final costService = ref.read(planCostServiceProvider);
    final account = await _readAccount();
    await _saver.flush();
    final stored = await loadUserPlan(_container.read, _region);
    if (!mounted) {
      return;
    }
    final next = import.apply(
      costService,
      stored,
      mode,
      startOf: (detail) => _startOf(detail, account),
    );
    final imported = {for (final row in import.rows) row.detail.id};
    try {
      // The selection comes last, as it is what drops the operators of a
      // replaced plan: a failure before it leaves all of them.
      await _userDataService.saveUserPlanOperators([
        for (final plan in next.operators)
          if (imported.contains(plan.operatorId)) plan,
      ]);
      await _userDataService.saveUserPlanSelection(next.selectedOperatorIds);
    } finally {
      if (mounted) {
        setState(() => _bulkNotice = null);
        ref.invalidate(planShortageOfProvider);
        await _reloadUserPlan();
      }
    }
  }

  void _setTab(_PlanTab tab) {
    if (tab == _activeTab) {
      return;
    }
    setState(() {
      _activeTab = tab;
      // Leaving the operators tab ends selection mode.
      if (tab != _PlanTab.operators) {
        _selectionMode = false;
        _pendingRemovalIds = const [];
      }
    });
  }

  OperatorSummary? _operatorOf(String id) =>
      _operators.where((operator) => operator.id == id).firstOrNull ??
      _forms[id];

  List<OperatorSummary> get _selectedOperators => [
        for (final id in _selectedOperatorIds)
          if (_operatorOf(id) case final operator?) operator,
      ];

  List<OperatorSummary> get _favoriteOperators => [
        for (final id in _favoriteOperatorIds)
          if (!_selectedOperatorIds.contains(id))
            if (_operatorOf(id) case final operator? when _isListed(operator))
              operator,
      ];

  /// Whether the page offers [operator] for the plan.
  bool _isListed(OperatorSummary operator) =>
      operator.unreleasedSource == null || ref.read(includeUnreleasedProvider);

  List<OperatorSummary> get _pickerOperators => filterPlanPickerOperators(
        operators: withPlanForms(
          _operators,
          ref.read(operatorFormsProvider).valueOrNull,
        ).where(_isListed).toList(),
        selectedIds: _selectedOperatorIds,
        query: _pickerQuery,
        i18n: ref.read(i18nProvider),
        names: ref.read(operatorSearchNamesProvider).valueOrNull ?? const {},
      );

  void _closePicker() {
    final picker = _picker;
    if (picker != null && picker.context.mounted) {
      Navigator.of(picker.context).pop();
    }
    _picker = null;
  }

  Future<void> _openPicker() async {
    if (_picker != null) {
      return;
    }
    await showPlanOperatorPicker(
      context: context,
      onAttach: (controller) => _picker = controller,
      query: () => _pickerQuery,
      onQueryChanged: (value) => _pickerQuery = value,
      operators: () => _pickerOperators,
      onAdd: _addOperator,
    );
    _picker = null;
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    ref.listen(regionProvider, (previous, next) => _loadPlanOperators());
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    // The picker offers the forms once their pack is there.
    ref.listen(operatorFormsProvider, (previous, next) => _picker?.refresh());
    ref.listen(dataRevisionProvider, (previous, next) {
      // The user data was imported or restored: an edit that waits belongs
      // to what was there before.
      unawaited(_saver.discard());
      _loadPlanOperators();
    });
    ref.listen(planSaveRevisionProvider, (previous, next) {
      if (!_isLoading) {
        _reloadUserPlan();
      }
    });
    // A favorite marked on another page shows up without a reload.
    ref.listen(operatorFavoritesProvider, (previous, next) {
      final favorites = next.valueOrNull;
      if (favorites == null || _isLoading) {
        return;
      }
      setState(() {
        _favoriteOperatorIds = favorites.where(_isKnown).toList();
      });
    });

    final compact = context.rdLayout == RdLayout.compact;
    final selectedOperators = _selectedOperators;
    final onOperatorsTab = _activeTab == _PlanTab.operators;

    final tabs = Semantics(
      label: i18n.t('rd.plan.tabsLabel'),
      container: true,
      child: RdSegmented<_PlanTab>(
        segments: [
          RdSegment(_PlanTab.operators, i18n.t('planPage.tabs.operators')),
          RdSegment(_PlanTab.summary, i18n.t('planPage.tabs.summary')),
        ],
        selected: _activeTab,
        onChanged: _setTab,
        height: 44,
      ),
    );

    final actions = <Widget>[
      if (!_selectionMode)
        RdIconButton(
          key: const Key('plan-cost-reference'),
          icon: Icons.table_chart_outlined,
          tooltip: i18n.t('rd.plan.reference.title'),
          onPressed: () => showPlanCostReferenceSheet(context),
        ),
      if (!_selectionMode && !_isLoading && _errorMessage.isEmpty)
        RdIconButton(
          key: const Key('plan-share'),
          icon: Icons.share_outlined,
          tooltip: i18n.t('rd.plan.share.title'),
          onPressed: _openShareSheet,
        ),
      if (!_selectionMode && onOperatorsTab && selectedOperators.isNotEmpty)
        RdIconButton(
          key: const Key('plan-selection-action'),
          icon: Icons.delete_outline,
          tooltip: i18n.t('rd.plan.selectForRemoval'),
          onPressed: _toggleSelectionMode,
        ),
      if (_selectionMode) ...[
        Semantics(
          label: i18n.t('rd.plan.removeSelected'),
          child: RdButton(
            key: const Key('plan-selection-action'),
            variant: RdButtonVariant.danger,
            icon: Icons.check,
            label: _pendingRemovalIds.isEmpty
                ? i18n.t('planPage.actions.removeOperator')
                : i18n.t('rd.plan.removeCount', {
                    'count': _pendingRemovalIds.length,
                  }),
            onPressed: _removeSelectedOperators,
          ),
        ),
        RdIconButton(
          key: const Key('plan-selection-cancel'),
          icon: Icons.close,
          tooltip: i18n.t('rd.plan.cancelSelection'),
          onPressed: _toggleSelectionMode,
        ),
      ],
      if (!_selectionMode)
        compact
            ? PlanAccentIconButton(
                key: const Key('plan-picker-open'),
                icon: Icons.add,
                tooltip: i18n.t('planPage.actions.addOperator'),
                onPressed: _openPicker,
              )
            : RdButton(
                key: const Key('plan-picker-open'),
                variant: RdButtonVariant.primary,
                icon: Icons.add,
                label: i18n.t('planPage.actions.addOperator'),
                onPressed: _openPicker,
              ),
    ];

    final header = RdPageHeader(
      title: i18n.t('shell.nav.plan'),
      actions: actions,
      bottom: compact ? tabs : null,
    );

    final Widget body;
    if (_errorMessage.isNotEmpty) {
      body = RdStatePanel(
        kind: RdStateKind.error,
        layout: RdStateLayout.left,
        title: i18n.t('rd.plan.loadFailed'),
        detail: _errorMessage,
        action: RdButton(
          label: i18n.t('planPage.actions.retry'),
          onPressed: _loadPlanOperators,
          variant: RdButtonVariant.tonal,
          height: context.rdLayout == RdLayout.compact ? 44 : 40,
        ),
      );
    } else if (_isLoading) {
      body = _OperatorsSkeleton(label: i18n.t('rd.plan.loading'));
    } else if (onOperatorsTab) {
      body = _buildOperatorsTab(
        i18n,
        selectedOperators,
        compact,
        includeUnreleased: includeUnreleased,
      );
    } else {
      body = _buildSummaryTab(i18n, compact);
    }

    final toastMessage = _toastMessage;
    return PlanPageFrame(
      header: header,
      side: onOperatorsTab &&
              !_selectionMode &&
              !_isLoading &&
              PlanPageFrame.sideFits(context)
          ? _buildSidePanel(i18n)
          : null,
      overlay: toastMessage == null
          ? null
          : PlanErrorToast(
              message: toastMessage,
              dismissLabel: i18n.t('rd.plan.dismissAlert'),
              onDismiss: _dismissToast,
            ),
      children: [
        if (!compact)
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: tabs,
            ),
          ),
        if (_failedIds.isNotEmpty && !_isLoading)
          PlanRetryNotice(
            key: const Key('plan-operators-failed'),
            text: i18n.t('rd.plan.operatorsFailed', {
              'count': _failedIds.length,
            }),
            retryLabel: i18n.t('kit.retry'),
            onRetry: _retryPacks,
          ),
        body,
      ],
    );
  }

  Widget _buildOperatorsTab(
    NexusI18n i18n,
    List<OperatorSummary> selectedOperators,
    bool compact, {
    required bool includeUnreleased,
  }) {
    final favoriteOperators = _favoriteOperators;
    final hasSelected = selectedOperators.isNotEmpty;

    RdAutoGrid grid(List<Widget> tiles) => RdAutoGrid(
          columns: compact ? 3 : null,
          minTileWidth: compact ? null : 132,
          gap: compact ? 10 : 12,
          children: tiles,
        );

    // What a screen reader hears for the name: the tile's unreleased badge
    // is only the source region's code.
    String spoken(OperatorSummary operator) => [
          operator.name,
          if (_classOf(i18n, operator) case final label?) '($label)',
          if (operator.unreleasedSource case final source?)
            '(${unreleasedLabel(i18n, source)})',
        ].join(' ');

    final tiles = ref.watch(planTilesProvider);
    final asBlocks = hasSelected && !_selectionMode && !tiles;
    final Widget content;
    if (asBlocks) {
      content = _buildBlocks(
        i18n,
        selectedOperators,
        compact,
        includeUnreleased: includeUnreleased,
      );
    } else if (hasSelected) {
      content = grid([
        for (final operator in selectedOperators)
          PlanOperatorTile(
            key: ValueKey('plan-operator-${operator.id}'),
            operatorId: operator.id,
            name: operator.name,
            rarity: operator.rarity,
            classLabel: _classOf(i18n, operator),
            unreleasedSource: operator.unreleasedSource,
            mode: _selectionMode ? PlanTileMode.pick : PlanTileMode.open,
            pending: _pendingRemovalIds.contains(operator.id),
            semanticLabel: !_selectionMode
                ? spoken(operator)
                : i18n.t(
                    _pendingRemovalIds.contains(operator.id)
                        ? 'rd.plan.unmarkForRemoval'
                        : 'rd.plan.markForRemoval',
                    {'name': spoken(operator)},
                  ),
            onTap: () => _openOperatorPlan(operator.id),
          ),
      ]);
    } else if (favoriteOperators.isNotEmpty) {
      content = grid([
        for (final operator in favoriteOperators)
          PlanOperatorTile(
            key: ValueKey('plan-favorite-${operator.id}'),
            operatorId: operator.id,
            name: operator.name,
            rarity: operator.rarity,
            classLabel: _classOf(i18n, operator),
            unreleasedSource: operator.unreleasedSource,
            mode: PlanTileMode.favorite,
            footer: i18n.t(
              compact ? 'rd.plan.addToPlanShort' : 'rd.plan.addToPlan',
            ),
            semanticLabel:
                i18n.t('rd.plan.addNamedToPlan', {'name': spoken(operator)}),
            onTap: () => _addOperator(operator.id),
          ),
      ]);
    } else {
      content = RdStatePanel(
        kind: RdStateKind.empty,
        layout: RdStateLayout.left,
        surface: RdStateSurface.inset,
        title: i18n.t('planPage.states.emptyTitle'),
        message: i18n.t('planPage.states.emptyDescription'),
      );
    }

    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: RdHeading(
                  hasSelected
                      ? i18n.t('planPage.sections.selected')
                      : i18n.t('planPage.sections.favorites'),
                  description: _selectionMode
                      ? i18n.t('planPage.states.selectionDescription')
                      : asBlocks
                          ? i18n.t('rd.plan.edit.description')
                          : hasSelected
                              ? i18n.t('rd.plan.listed')
                              : i18n.t('rd.plan.fromFavorites'),
                  fontSize: compact ? 16 : 17,
                  descriptionStyle: compact
                      ? RdText.caption
                      : RdText.caption.copyWith(fontSize: 13),
                ),
              ),
              if (hasSelected && !_selectionMode) ...[
                const SizedBox(width: 8),
                RdIconButton(
                  key: const Key('plan-view-toggle'),
                  icon: tiles
                      ? Icons.view_agenda_outlined
                      : Icons.grid_view_outlined,
                  tooltip: i18n.t(
                    tiles ? 'rd.plan.view.list' : 'rd.plan.view.tiles',
                  ),
                  size: compact ? 44 : 40,
                  onPressed: () =>
                      ref.read(planTilesProvider.notifier).state = !tiles,
                ),
              ],
            ],
          ),
          SizedBox(height: compact ? 12 : 14),
          content,
          if (hasSelected && !_selectionMode) ...[
            SizedBox(height: compact ? 14 : 16),
            _buildBulkActions(i18n, compact),
          ],
        ],
      ),
    );
  }

  /// The class of a form, which has the name of its base operator.
  String? _classOf(NexusI18n i18n, OperatorSummary operator) =>
      _forms.containsKey(operator.id)
          ? i18n.profession(operator.profession)
          : null;

  /// The planned operators, each opening into its steps.
  Widget _buildBlocks(
    NexusI18n i18n,
    List<OperatorSummary> operators,
    bool compact, {
    required bool includeUnreleased,
  }) {
    final costService = ref.read(planCostServiceProvider);
    final account = ref.watch(accountProfileProvider).valueOrNull;
    final entries = {
      for (final entry in _summaryTotals()?.entries ?? const <PlanCostEntry>[])
        entry.detail.id: entry,
    };
    if (_summaryErrorMessage.isNotEmpty) {
      return RdStatePanel(
        kind: RdStateKind.error,
        layout: RdStateLayout.left,
        surface: RdStateSurface.inset,
        title: i18n.t('rd.plan.loadFailed'),
        detail: _summaryErrorMessage,
        action: RdButton(
          label: i18n.t('planPage.actions.retry'),
          onPressed: _loadSummaryEntries,
          variant: RdButtonVariant.tonal,
          height: compact ? 44 : 40,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, operator) in operators.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          if (entries[operator.id]
              case PlanCostEntry(:final detail, :final plan))
            PlanOperatorBlock(
              key: ValueKey('plan-block-${operator.id}'),
              i18n: i18n,
              costService: costService,
              detail: detail,
              plan: plan,
              itemsById: _itemsById,
              showsModule: (module) => _aheadModules.shows(
                module,
                plan,
                includeUnreleased: includeUnreleased,
              ),
              expanded: _expandedIds.contains(operator.id),
              progressOpen: _progressIds.contains(operator.id),
              onToggle: () => _toggle(_expandedIds, operator.id),
              onToggleProgress: () => _toggle(_progressIds, operator.id),
              onChanged: _updatePlan,
              onOpenDetail: () => _openOperatorPlan(operator.id),
              onUseAccount: switch (account?.operator(operator.id)) {
                final owned? => () => _updatePlan(
                      costService.raiseTargetToCurrent(
                        detail,
                        applyAccountOperator(plan, owned),
                      ),
                    ),
                null => null,
              },
            )
          else
            const RdPulse(
              child: RdSkeleton(height: 60, radius: RdRadii.card),
            ),
        ],
      ],
    );
  }

  /// The plan's totals beside the operators; null while there are none.
  Widget? _buildSidePanel(NexusI18n i18n) {
    final totals = _summaryTotals();
    if (totals == null || _summaryErrorMessage.isNotEmpty) {
      return null;
    }
    final issues = planIssueMessages(i18n, totals.breakdown.issues);
    return RdCard.tile(
      key: const Key('plan-totals-panel'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(
            i18n.t('rd.plan.totals.title'),
            description: i18n.t('rd.plan.totals.operators', {
              'count': formatPlanNumber(totals.breakdown.operatorCount),
            }),
            fontSize: 17,
            descriptionStyle: RdText.caption,
          ),
          if (totals.showExp || totals.showLmd) ...[
            const SizedBox(height: 12),
            _buildResources(i18n, totals, inset: true),
          ],
          if (issues.isNotEmpty) ...[
            const SizedBox(height: 12),
            PlanValidationBox(messages: issues),
          ],
          if (_buildAhead(i18n, totals) case final ahead?) ...[
            const SizedBox(height: 12),
            ahead,
          ],
          const SizedBox(height: 16),
          _buildFarming(totals),
          const SizedBox(height: 18),
          RdHeading(i18n.t('planPage.summary.materialsTitle')),
          const SizedBox(height: 8),
          _buildMaterials(i18n, totals, columns: 3),
        ],
      ),
    );
  }

  /// The part of the totals that is for modules of a region ahead.
  Widget? _buildAhead(
    NexusI18n i18n,
    PlanTotals<PlanAggregateBreakdown> totals,
  ) {
    final ahead = totals.breakdown.ahead;
    return PlanAheadNotice.isNeeded(ahead)
        ? PlanAheadNotice(
            i18n: i18n,
            ahead: ahead,
            sources: planAheadSources(totals.entries),
            onRetry: _retryPacks,
          )
        : null;
  }

  /// EXP and LMD of the plan with what the inventory lacks.
  Widget _buildResources(
    NexusI18n i18n,
    PlanTotals<PlanAggregateBreakdown> totals, {
    required bool inset,
  }) {
    final compact = context.rdLayout == RdLayout.compact;
    final farming = totals.farming;
    final lmdItemId = totals.lmdId;
    final lmdShortage = totals.lmdShortage;
    final expShortage = totals.expRecords.shortage;
    final expLabel = i18n.t('rd.plan.exp');
    final lmdLabel = i18n.t('rd.plan.lmd');
    return RdAutoGrid(
      columns: 2,
      gap: compact || inset ? 10 : 12,
      children: [
        if (totals.showExp)
          PlanResourceCard(
            inset: inset,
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
        if (totals.showLmd)
          PlanResourceCard(
            inset: inset,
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
    );
  }

  Widget _buildFarming(PlanTotals<PlanAggregateBreakdown> totals) =>
      PlanFarmSection(
        breakdown: totals.breakdown,
        farming: totals.farming,
        itemsById: _itemsById,
        formulas: _buildingFormulas,
      );

  Widget _buildMaterials(
    NexusI18n i18n,
    PlanTotals<PlanAggregateBreakdown> totals, {
    int? columns,
  }) =>
      PlanMaterialsGrid(
        materials: totals.breakdown.materials,
        emptyLabel: i18n.t('planPage.detail.noMaterials'),
        itemsById: _itemsById,
        formulas: _buildingFormulas,
        columns: columns,
        expanded: _summaryExpandRecipes,
        showShortage: true,
        onToggleExpand: () =>
            setState(() => _summaryExpandRecipes = !_summaryExpandRecipes),
      );

  /// "Everyone to Elite 2 Lv.60" and "max everything"; each asks first.
  Widget _buildBulkActions(NexusI18n i18n, bool compact) {
    final height = compact ? 44.0 : 40.0;
    final promote = RdButton(
      key: const Key('plan-bulk-elite2'),
      label: i18n.t('rd.plan.bulk.elite2'),
      icon: Icons.keyboard_arrow_up,
      variant: RdButtonVariant.tonal,
      height: height,
      expand: compact,
      onPressed: _bulkBusy ? null : _confirmPromoteAll,
    );
    final max = RdButton(
      key: const Key('plan-bulk-max'),
      label: i18n.t('rd.plan.bulk.max'),
      icon: Icons.keyboard_double_arrow_up,
      variant: RdButtonVariant.tonal,
      height: height,
      expand: compact,
      onPressed: _bulkBusy ? null : _confirmMaxAll,
    );
    final notice = _bulkNotice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          i18n.t('rd.plan.bulk.title'),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: RdColors.text,
          ),
        ),
        const SizedBox(height: 2),
        Text(i18n.t('rd.plan.bulk.description'), style: RdText.caption),
        const SizedBox(height: 10),
        if (compact) ...[
          promote,
          const SizedBox(height: 8),
          max,
        ] else
          Wrap(spacing: 8, runSpacing: 8, children: [promote, max]),
        if (notice != null) ...[
          const SizedBox(height: 10),
          RdNotice(
            key: const Key('plan-bulk-notice'),
            text: notice.text,
            tone: notice.failed ? RdNoticeTone.warn : RdNoticeTone.info,
          ),
        ],
      ],
    );
  }

  ({
    List<OperatorDetail> details,
    UserPlan plan,
    Map<String, ItemEntry> items,
    PlanTotals<PlanAggregateBreakdown>? totals,
  })? _summaryMemo;

  /// Summary totals, recomputed only when the loaded details, the plan or
  /// the item references change (not on every rebuild of the tab).
  PlanTotals<PlanAggregateBreakdown>? _summaryTotals() {
    final memo = _summaryMemo;
    if (memo != null &&
        identical(memo.details, _summaryDetails) &&
        identical(memo.plan, _userPlan) &&
        identical(memo.items, _itemsById)) {
      return memo.totals;
    }
    final costService = ref.read(planCostServiceProvider);
    final entries = resolvePlanEntries(costService, _summaryDetails, _userPlan);
    final totals = entries.isEmpty
        ? null
        : PlanTotals.aggregate(costService, entries, _itemsById);
    _summaryMemo = (
      details: _summaryDetails,
      plan: _userPlan,
      items: _itemsById,
      totals: totals,
    );
    return totals;
  }

  Widget _buildSummaryTab(NexusI18n i18n, bool compact) {
    if (_summaryErrorMessage.isNotEmpty) {
      return RdStatePanel(
        kind: RdStateKind.error,
        layout: RdStateLayout.left,
        title: i18n.t('planPage.summary.errorTitle'),
        detail: _summaryErrorMessage,
      );
    }
    if (_summaryLoading) {
      return _SummarySkeleton(label: i18n.t('rd.plan.loading'));
    }

    final totals = _summaryTotals();
    if (totals == null) {
      return RdStatePanel(
        kind: RdStateKind.empty,
        layout: RdStateLayout.left,
        surface: RdStateSurface.inset,
        title: i18n.t('planPage.summary.emptyTitle'),
        message: i18n.t('rd.plan.summaryEmpty'),
      );
    }

    final entries = totals.entries;
    final breakdown = totals.breakdown;
    final showExp = totals.showExp;
    final showOverview = showExp || totals.showLmd;
    final expLabel = i18n.t('rd.plan.exp');
    final gap = compact ? 10.0 : 14.0;

    final countCard = _CountCard(
      label: i18n.t('planPage.summary.operators'),
      value: formatPlanNumber(breakdown.operatorCount),
      compact: compact,
    );

    final resources = _buildResources(i18n, totals, inset: false);

    final farmingCard = RdCard.tile(
      padding: EdgeInsets.all(compact ? 14 : 16),
      child: _buildFarming(totals),
    );

    final Widget? records = showExp && totals.expRecords.records.isNotEmpty
        ? PlanExpRecordsBlock(
            records: totals.expRecords,
            i18n: i18n,
            expLabel: expLabel,
            onOpenItem: (itemId) => context.push('/items/$itemId'),
          )
        : null;

    final issues = planIssueMessages(i18n, breakdown.issues);
    final validation = issues.isEmpty
        ? null
        : PlanValidationBox(
            title: i18n.t('planPage.summary.validationTitle'),
            messages: issues,
          );

    final ahead = _buildAhead(i18n, totals);

    final materialsHeading = RdHeading(
      i18n.t('planPage.summary.materialsTitle'),
      description: i18n.t('planPage.summary.materialsDescription'),
      fontSize: compact ? 15 : 17,
      descriptionStyle:
          compact ? RdText.caption : RdText.caption.copyWith(fontSize: 13),
    );
    final materialsGrid = _buildMaterials(i18n, totals);

    final routes = Semantics(
      label: i18n.t('rd.plan.routesLabel'),
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) SizedBox(height: compact ? 8 : 10),
            _RouteCard(
              entry: entries[i],
              compact: compact,
              unreleasedLabel: switch (entries[i].detail.unreleasedSource) {
                final source? => unreleasedLabel(i18n, source),
                null => null,
              },
              routeLabel: planRouteLabel(
                i18n,
                ref.read(planCostServiceProvider),
                entries[i].detail,
                entries[i].plan,
              ),
              actionLabel: i18n.t('planPage.summary.openDetail'),
              onOpen: () => _openOperatorPlan(entries[i].detail.id),
            ),
          ],
        ],
      ),
    );

    List<Widget> spaced(List<Widget?> children) {
      final present = children.whereType<Widget>().toList();
      return [
        for (var i = 0; i < present.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          present[i],
        ],
      ];
    }

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced([
          countCard,
          if (showOverview) resources,
          records,
          if (showOverview || breakdown.materials.isNotEmpty) farmingCard,
          validation,
          ahead,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              materialsHeading,
              const SizedBox(height: 12),
              materialsGrid,
            ],
          ),
          routes,
        ]),
      );
    }

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        countCard,
        if (showOverview) resources,
        records,
        if (showOverview || breakdown.materials.isNotEmpty) farmingCard,
        validation,
        ahead,
        routes,
      ]),
    );
    final right = RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [materialsHeading, const SizedBox(height: 14), materialsGrid],
      ),
    );

    // `flex: 1 1 320px; max-width: 420px` | `flex: 999 1 420px`, wrapping.
    return LayoutBuilder(
      builder: (context, constraints) {
        const gutter = 18.0;
        if (constraints.maxWidth < 320 + gutter + 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, const SizedBox(height: gutter), right],
          );
        }
        final free = constraints.maxWidth - gutter - 740;
        final leftWidth = (320 + free / 1000).clamp(320.0, 420.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: leftWidth, child: left),
            const SizedBox(width: gutter),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

/// "집계 오퍼레이터" count card.
class _CountCard extends StatelessWidget {
  const _CountCard({
    required this.label,
    required this.value,
    required this.compact,
  });

  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final labelText = Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        letterSpacing: 0.96,
        color: RdColors.muted,
      ),
    );
    final valueText = Text(
      value,
      key: const Key('plan-summary-count'),
      style: RdText.mono(fontSize: compact ? 24 : 26),
    );
    return RdCard(
      radius: RdRadii.tile,
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
          : const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: compact
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [Expanded(child: labelText), valueText],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelText, const SizedBox(height: 4), valueText],
            ),
    );
  }
}

/// Per-operator route row with the "open detail" link.
class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.entry,
    required this.compact,
    required this.routeLabel,
    required this.actionLabel,
    required this.onOpen,
    this.unreleasedLabel,
  });

  final PlanCostEntry entry;
  final bool compact;

  /// Badge text of an operator the region has not released.
  final String? unreleasedLabel;
  final String routeLabel;
  final String actionLabel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return RdCard(
      radius: RdRadii.tile,
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          RdPortrait(
            charId: entry.detail.id,
            name: entry.detail.name,
            size: compact ? 44 : 48,
            radius: RdRadii.control,
          ),
          SizedBox(width: compact ? 10 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // The badge moves under the name where the column is
                // narrow (PC, beside the materials).
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      entry.detail.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 14 : 15,
                        fontWeight: FontWeight.w700,
                        color: RdColors.text,
                      ),
                    ),
                    if (unreleasedLabel case final label?)
                      UnreleasedBadge(
                        key: ValueKey(
                          'plan-route-unreleased-${entry.detail.id}',
                        ),
                        label: label,
                        small: true,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  routeLabel,
                  style: planRouteStyle(
                    entry.detail,
                    fontSize: compact ? 11 : 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          RdButton(
            label: actionLabel,
            onPressed: onOpen,
            variant: RdButtonVariant.tonal,
            height: compact ? 44 : 38,
          ),
        ],
      ),
    );
  }
}

class _OperatorsSkeleton extends StatelessWidget {
  const _OperatorsSkeleton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    return Semantics(
      label: label,
      container: true,
      child: RdCard.tile(
        child: RdPulse(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const RdSkeleton(height: 20, widthFactor: 0.36),
              const SizedBox(height: 14),
              RdAutoGrid(
                columns: compact ? 2 : null,
                minTileWidth: compact ? null : 132,
                gap: compact ? 10 : 12,
                children: [
                  for (var index = 0; index < 4; index++)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: RdColors.inner,
                        borderRadius: BorderRadius.circular(RdRadii.card),
                      ),
                      child: const Column(
                        children: [
                          RdSkeleton(
                            width: 84,
                            height: 84,
                            radius: 24,
                            color: RdColors.soft,
                          ),
                          SizedBox(height: 10),
                          RdSkeleton(widthFactor: 0.72),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummarySkeleton extends StatelessWidget {
  const _SummarySkeleton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    const block = RdSkeleton(
      height: 96,
      radius: RdRadii.card,
      color: RdColors.white5,
    );
    return Semantics(
      label: label,
      container: true,
      child: RdCard.tile(
        child: RdPulse(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const RdSkeleton(height: 20, widthFactor: 0.36),
              const SizedBox(height: 12),
              if (compact) ...[
                block,
                const SizedBox(height: 12),
                block,
                const SizedBox(height: 12),
                block,
              ] else
                const RdAutoGrid(
                  columns: 3,
                  children: [block, block, block],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
