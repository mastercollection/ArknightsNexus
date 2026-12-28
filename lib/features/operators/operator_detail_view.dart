import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/image_source.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/operator_forms.dart';
import '../../domain/packs/preview.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/image_cache_service.dart';
import '../../services/operator_service.dart';
import '../../services/rich_description.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/resolved_image_provider.dart';
import '../dps/dps_controller.dart' show dpsModesOf;
import '../dps/dps_tool.dart';
import '../modules/modules_tool.dart';
import '../recruit/recruit_tool.dart';
import '../shared/app_prefs.dart';
import '../shared/operator_favorites.dart';
import '../shared/operator_lookup.dart';
import '../shared/operator_obtain.dart';
import '../shared/preview_content.dart';
import '../shared/workspace_navigation.dart';
import '../stages/stages_screen.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'operator_detail_extras.dart';
import 'operator_detail_panels.dart';
import 'operator_detail_view_model.dart';
import 'operator_list_extras.dart';
import 'operator_token_panel.dart';
import 'operators_common.dart';
import 'sections/operator_related_block.dart';
import 'sections/operator_sections.dart';

/// Detail sections, shown as tabs (they were collapsible panels on one long
/// page before the redesign).
enum DetailSection { stats, abilities, tokens, potentials, modules, skills }

/// Where the detail is rendered.
enum OperatorDetailMode {
  /// Full page (phone / tablet): header bar, sticky tabs, bottom action bar.
  page,

  /// Right-hand pane of the PC master-detail workspace.
  pane,
}

/// Port of `src/pages/operators/[operatorId].vue`.
///
/// Loads the operator, its terms and plan state; keeps the elite/level,
/// stat bonus, ability tab, skill and section selection; marks the favorite
/// through `operatorFavoritesProvider` and adds the operator to the plan.
///
/// After its own tabs come the sections of `operatorSectionsProvider` that
/// are available and apply to the operator; a section is built only while
/// its tab is open.
///
/// An operator of the region shows at once; what the packs add to it (its
/// other classes and versions, the modules of a region ahead) follows. The
/// page of a form or a reserve operator waits for the pack that has it.
class OperatorDetailView extends ConsumerStatefulWidget {
  const OperatorDetailView({
    required this.operatorId,
    required this.mode,
    required this.onBack,
    super.key,
  });

  final String operatorId;
  final OperatorDetailMode mode;

  /// Header back button (page: pop or return to the list; pane: deselect).
  final VoidCallback onBack;

  @override
  ConsumerState<OperatorDetailView> createState() => _OperatorDetailViewState();
}

class _OperatorDetailViewState extends ConsumerState<OperatorDetailView> {
  OperatorDetail? _operator;
  bool _isLoading = true;
  String _errorMessage = '';
  Map<String, String> _terms = const {};
  Map<String, ImageProvider> _skillIcons = const {};
  Map<String, ImageProvider> _moduleTypeIcons = const {};
  Map<String, ImageProvider> _moduleEquipIcons = const {};

  /// Stage ids to their codes (`main_03-08` to `3-8`), for mission links.
  Map<String, String> _stageCodes = const {};

  /// Every operator of the region, for the links to others; empty until
  /// loaded.
  List<OperatorSummary> _allOperators = const [];
  int _loadToken = 0;

  /// What the packs say of [_operator]; null until they are loaded.
  OperatorLookup? _lookup;
  ProviderSubscription<AsyncValue<OperatorLookup?>>? _lookupSub;

  /// [_extrasOf]'s last result and what it was made of.
  OperatorListExtras _extras = const OperatorListExtras();
  (OperatorFormsData?, List<OperatorSummary>)? _extrasFrom;

  // Plan membership.
  bool _inPlan = false;
  bool _addingToPlan = false;

  /// While the full portrait is looked up, before the viewer opens.
  bool _openingPortrait = false;

  int _elite = 0;
  int _level = 1;
  StatBonusSelection _bonus = const StatBonusSelection();
  int _abilitiesEliteTab = 0;
  String? _selectedSkillId;
  int _selectedSkillLevel = 1;
  String? _selectedTokenId;
  String? _selectedTokenSkillId;
  DetailSection _section = DetailSection.stats;

  /// The open registry section's id; null while one of the page's own
  /// [DetailSection]s is open.
  String? _extraSectionId;

  final _scrollController = ScrollController();

  ProviderSubscription<RegionCode>? _regionSub;
  ProviderSubscription<int>? _revisionSub;

  bool get _compact => widget.mode == OperatorDetailMode.page;

  OperatorOrigin get _origin => _lookup?.origin ?? OperatorOrigin.released;

  /// The operator whose forms the page belongs to: itself, but for a form.
  String get _baseId => _lookup?.baseId ?? widget.operatorId;

  @override
  void initState() {
    super.initState();
    _regionSub = ref.listenManual(regionProvider, (_, __) {
      _retryFailedSources();
      // The other region names its operators in its own language.
      _allOperators = const [];
      _load();
    });
    _revisionSub = ref.listenManual(dataRevisionProvider, (_, __) => _load());
    _load();
  }

  @override
  void didUpdateWidget(OperatorDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.operatorId != widget.operatorId) {
      // Selecting another operator (PC list) keeps the elite and section,
      // like the canvas, but resets skill/module picks and scrolls to top.
      _bonus = const StatBonusSelection();
      _selectedSkillId = null;
      _selectedSkillLevel = 1;
      _selectedTokenId = null;
      _selectedTokenSkillId = null;
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      _load();
    }
  }

  @override
  void dispose() {
    _regionSub?.close();
    _revisionSub?.close();
    _lookupSub?.close();
    _scrollController.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Loading
  // -------------------------------------------------------------------------

  Future<void> _load() async {
    final token = ++_loadToken;
    final region = ref.read(regionProvider);
    final operatorId = widget.operatorId;
    final stale = _operator != null && _operator!.id != operatorId;
    if (!_isLoading || _errorMessage.isNotEmpty || stale) {
      setState(() {
        _isLoading = true;
        _errorMessage = '';
        if (stale) {
          _operator = null;
          _lookup = null;
        }
      });
    }

    final extras = operatorLookupOfProvider((region, operatorId));
    // The new one first: the provider is not disposed of between two loads
    // of the same operator.
    final lastSub = _lookupSub;
    final lookupSub = _lookupSub = ref.listenManual(extras, (_, next) {
      if (token == _loadToken && !_isLoading && !next.isLoading) {
        _onLookup(token, region, next.valueOrNull);
      }
    });
    lastSub?.close();

    try {
      final released = await ref
          .read(operatorServiceProvider)
          .getOperatorDetail(region, operatorId);
      var lookup = released == null ? await ref.read(extras.future) : null;
      var operator = released == null
          ? lookup?.detail
          : released.copyWith(modules: ownModulesOf(released));
      final sync = ref.read(regionSyncServiceProvider);
      final terms = await sync.getRegionTerms(region);
      final stageCodes = await _stageCodesFor(region, operator, lookup);
      final userData = ref.read(userDataServiceProvider);
      var inPlan = false;
      try {
        final plan = await userData.getUserPlan();
        inPlan = plan.selectedOperatorIds.contains(operatorId);
      } catch (_) {
        // The add button stays available; adding reports its own failure.
      }

      final images = ref.read(imageCacheServiceProvider);
      var skillIcons = <String, ImageProvider>{};
      var typeIcons = <String, ImageProvider>{};
      var equipIcons = <String, ImageProvider>{};
      if (operator != null) {
        try {
          await images.prefetch([
            ImageRequest(kind: CachedImageKind.portrait, id: operator.id),
          ]);
        } catch (_) {
          // The portrait widget has its own fallback.
        }
        skillIcons = await _resolveAll(images, {
          for (final skill in [
            ...operator.skills,
            for (final token in operator.tokens) ...token.detail.skills,
          ])
            skill.id: (
              CachedImageKind.skillIcon,
              (skill.iconId ?? skill.id).trim()
            ),
        });
        typeIcons = await _resolveTypeIcons(images, operator.modules);
        equipIcons = await _resolveEquipIcons(images, operator.modules);
      }

      if (!mounted || token != _loadToken) {
        return;
      }
      // Where the packs were there first, the page shows whole.
      final late = lookup == null ? lookupSub.read().valueOrNull : null;
      if (late != null) {
        lookup = late;
        operator = late.detail;
      }
      setState(() {
        _operator = operator;
        _lookup = lookup;
        _terms = terms;
        _skillIcons = skillIcons;
        _moduleTypeIcons = typeIcons;
        _moduleEquipIcons = equipIcons;
        _stageCodes = stageCodes;
        _inPlan = inPlan;
        _abilitiesEliteTab = _elite;
        _normalizeSelection();
      });
      if (operator != null) {
        // Not awaited: the page is ready without the links to others.
        _loadRelated(token, region);
      }
      if (late != null) {
        _loadModuleAssets(token, region, late);
      }
    } catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _operator = null;
        _errorMessage = failureText(ref.read(i18nProvider), error);
      });
    } finally {
      if (mounted && token == _loadToken) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Adds what the packs have to the page, when they come after it or load
  /// at last.
  void _onLookup(int token, RegionCode region, OperatorLookup? lookup) {
    if (lookup == null) {
      return;
    }
    if (_operator == null) {
      _load();
      return;
    }
    setState(() {
      _operator = lookup.detail;
      _lookup = lookup;
      _normalizeSelection();
    });
    _loadModuleAssets(token, region, lookup);
  }

  /// The pictures and stage codes of modules that came with the packs.
  Future<void> _loadModuleAssets(
    int token,
    RegionCode region,
    OperatorLookup lookup,
  ) async {
    final modules = [
      for (final module in lookup.detail.modules)
        if (module.unreleasedSource != null) module,
    ];
    if (modules.isEmpty) {
      return;
    }
    final images = ref.read(imageCacheServiceProvider);
    final typeIcons = await _resolveTypeIcons(images, modules);
    final equipIcons = await _resolveEquipIcons(images, modules);
    if (!mounted || token != _loadToken) {
      return;
    }
    final stageCodes = _stageCodes.isEmpty
        ? await _stageCodesFor(region, lookup.detail, lookup)
        : _stageCodes;
    if (!mounted || token != _loadToken) {
      return;
    }
    setState(() {
      _moduleTypeIcons = {..._moduleTypeIcons, ...typeIcons};
      _moduleEquipIcons = {..._moduleEquipIcons, ...equipIcons};
      _stageCodes = stageCodes;
    });
  }

  /// The codes of the region's stages, where the page names a stage.
  Future<Map<String, String>> _stageCodesFor(
    RegionCode region,
    OperatorDetail? operator,
    OperatorLookup? lookup,
  ) async {
    if (operator == null ||
        (lookup?.unlockStageIds ?? const []).isEmpty &&
            operator.modules.every((module) => module.missions.isEmpty)) {
      return const {};
    }
    try {
      return await ref
          .read(regionSyncServiceProvider)
          .getRegionStageCodes(region);
    } catch (_) {
      // A mission then links to its stage without naming it.
      return const {};
    }
  }

  /// Loads the packs again that failed, and the operator where it is in one.
  void _retryExtras() {
    final region = ref.read(regionProvider);
    if (ref.read(operatorFormsOfProvider(region)).hasError) {
      ref.invalidate(operatorFormsOfProvider(region));
    }
    final modules = previewShardOfProvider((region, PreviewShard.modules));
    if (ref.read(modules).hasError) {
      ref.invalidate(modules);
    }
    _retryFailedSources();
    if (_operator == null) {
      _load();
    }
  }

  /// Loads the packs of [_versionSources] again that failed. Such a region
  /// need not ever be the selected one, whose packs are asked for again by
  /// themselves (`retriedOnReturn`).
  void _retryFailedSources() {
    final sources =
        _versionSources(includeUnreleased: ref.read(includeUnreleasedProvider));
    for (final source in sources) {
      if (ref.read(operatorFormsOfProvider(source)).hasError) {
        ref.invalidate(operatorFormsOfProvider(source));
      }
    }
  }

  Future<Map<String, ImageProvider>> _resolveTypeIcons(
    ImageCacheService images,
    List<OperatorModule> modules,
  ) =>
      _resolveAll(images, {
        for (final module in modules)
          module.uniEquipId: (
            CachedImageKind.moduleType,
            module.typeIcon.trim(),
          ),
      });

  Future<Map<String, ImageProvider>> _resolveEquipIcons(
    ImageCacheService images,
    List<OperatorModule> modules,
  ) =>
      _resolveAll(images, {
        for (final module in modules)
          module.uniEquipId: (
            CachedImageKind.moduleEquip,
            _moduleEquipRequestId(module) ?? '',
          ),
      });

  /// The region's operators, for the links to others.
  Future<void> _loadRelated(int token, RegionCode region) async {
    try {
      final all = await ref
          .read(operatorServiceProvider)
          .listOperators(OperatorQuery(region: region));
      if (mounted && token == _loadToken) {
        setState(() => _allOperators = all);
      }
    } catch (_) {
      // The block stays out.
    }
  }

  Future<Map<String, ImageProvider>> _resolveAll(
    ImageCacheService images,
    Map<String, (CachedImageKind, String)> requests,
  ) async {
    final valid = {
      for (final entry in requests.entries)
        if (entry.value.$2.isNotEmpty) entry.key: entry.value,
    };
    try {
      await images.prefetch([
        for (final request in valid.values)
          ImageRequest(kind: request.$1, id: request.$2),
      ]);
    } catch (_) {
      // Fallback UI covers missing images.
    }
    final resolved = <String, ImageProvider>{};
    await Future.wait(
      valid.entries.map((entry) async {
        try {
          final image = await images.resolve(
            ImageRequest(kind: entry.value.$1, id: entry.value.$2),
          );
          final provider = resolvedImageProvider(image);
          if (provider != null) {
            resolved[entry.key] = provider;
          }
        } catch (_) {
          // Ignore individual failures.
        }
      }),
    );
    return resolved;
  }

  String? _moduleEquipRequestId(OperatorModule module) {
    final icon = module.uniEquipIcon.trim();
    if (icon.isEmpty) {
      return null;
    }
    if (module.typeIcon.trim().toLowerCase() == 'original') {
      return 'original';
    }
    return icon;
  }

  /// The page's `watchEffect` guards.
  void _normalizeSelection() {
    final operator = _operator;
    if (operator == null) {
      return;
    }
    if (_elite >= operator.eliteCaps.length ||
        operator.eliteCaps[_elite] == 0) {
      _elite = 0;
    }
    if (_abilitiesEliteTab >= operator.eliteCaps.length) {
      _abilitiesEliteTab = 0;
    }
    final maxLevel = _maxLevel(operator);
    if (_level > maxLevel) {
      _level = maxLevel;
    }
    if (_level < 1) {
      _level = 1;
    }
    _selectedSkillId ??=
        operator.skills.isEmpty ? null : operator.skills.first.id;
    final levels = _selectedSkill(operator)?.levels.length ?? 1;
    if (_selectedSkillLevel > levels) {
      _selectedSkillLevel = levels;
    }
    if (!_sections(operator).contains(_section)) {
      _section = DetailSection.stats;
    }
    if (_extraSectionId != null &&
        !_extraSections(operator)
            .any((section) => section.id == _extraSectionId)) {
      _extraSectionId = null;
    }
    final token = _selectedToken(operator);
    if (token?.id != _selectedTokenId) {
      _selectedTokenId = token?.id;
      _selectedTokenSkillId = null;
    }
  }

  /// The selected summon, else the first; null without summons.
  OperatorToken? _selectedToken(OperatorDetail operator) {
    for (final token in operator.tokens) {
      if (token.id == _selectedTokenId) {
        return token;
      }
    }
    return operator.tokens.isEmpty ? null : operator.tokens.first;
  }

  OperatorSkill? _selectedTokenSkill(OperatorDetail token) {
    for (final skill in token.skills) {
      if (skill.id == _selectedTokenSkillId) {
        return skill;
      }
    }
    return token.skills.isEmpty ? null : token.skills.first;
  }

  int _maxLevel(OperatorDetail operator) {
    return _elite < operator.eliteCaps.length ? operator.eliteCaps[_elite] : 1;
  }

  OperatorSkill? _selectedSkill(OperatorDetail operator) {
    for (final skill in operator.skills) {
      if (skill.id == _selectedSkillId) {
        return skill;
      }
    }
    return operator.skills.isEmpty ? null : operator.skills.first;
  }

  /// Summons, potentials, modules and skills only exist when the operator
  /// has them (`v-if`).
  List<DetailSection> _sections(OperatorDetail operator) {
    return [
      DetailSection.stats,
      DetailSection.abilities,
      if (operator.tokens.isNotEmpty) DetailSection.tokens,
      if (operator.potentials.isNotEmpty) DetailSection.potentials,
      if (operator.modules.isNotEmpty) DetailSection.modules,
      if (operator.skills.isNotEmpty) DetailSection.skills,
    ];
  }

  /// The registry sections shown for [operator], in the registry's order.
  /// The game has no files, voice or outfits of a reserve operator.
  List<OperatorSection> _extraSections(OperatorDetail operator) {
    return [
      if (_origin != OperatorOrigin.reserve)
        for (final section in ref.read(operatorSectionsProvider))
          if (section.available && section.appliesTo(operator)) section,
    ];
  }

  // -------------------------------------------------------------------------
  // Links to others
  // -------------------------------------------------------------------------

  OperatorListExtras _extrasOf(OperatorFormsData? data) {
    final from = (data, _allOperators);
    if (_extrasFrom != from) {
      _extrasFrom = from;
      _extras = data == null
          ? const OperatorListExtras()
          : OperatorListExtras.of(data, _allOperators);
    }
    return _extras;
  }

  /// The operator and its forms, for the switch between them; empty for one
  /// that has none.
  List<(String, String)> _classes(OperatorListExtras extras) {
    final forms = extras.formsOf(_baseId);
    return [
      if (forms.isNotEmpty)
        for (final operator in _allOperators)
          if (operator.id == _baseId) (operator.id, operator.profession),
      for (final form in forms) (form.id, form.profession),
    ];
  }

  /// The regions that the unreleased operators of the list come from: their
  /// data alone says whose versions these are. None without
  /// [includeUnreleased].
  Set<RegionCode> _versionSources({required bool includeUnreleased}) => {
        if (includeUnreleased && _origin == OperatorOrigin.released)
          for (final operator in _allOperators)
            if (operator.unreleasedSource case final source?)
              RegionCode.parse(source),
      };

  /// The other versions of the operator that the region's data has. One the
  /// region has not released is there only with [includeUnreleased]: its own
  /// data then does not know the pair, so [ahead], that of the regions the
  /// unreleased operators come from, is asked for it.
  List<OperatorSummary> _versions(
    OperatorListExtras extras,
    Iterable<OperatorFormsData> ahead, {
    required bool includeUnreleased,
  }) {
    final ids = {
      ...?_lookup?.versions,
      for (final data in ahead) ...data.otherVersionsOf(widget.operatorId),
    };
    if (ids.isEmpty) {
      return const [];
    }
    final known = {
      for (final operator in [
        ...extras.reserve,
        ...extras.forms,
        ..._allOperators,
      ])
        operator.id: operator,
    };
    return [
      for (final id in ids)
        if (known[id] case final operator?)
          if (includeUnreleased || !operator.isUnreleased) operator,
    ];
  }

  /// Whether the page lacks something because a pack failed. One that is
  /// not published has nothing to miss, and nobody misses what the user does
  /// not want to see.
  bool _lacksExtras(
    AsyncValue<OperatorFormsData> forms,
    Iterable<AsyncValue<OperatorFormsData>> ahead, {
    required bool includeUnreleased,
  }) {
    if (ahead.any(_failed)) {
      return true;
    }
    if (_lookup?.extrasFailed != true) {
      return false;
    }
    return _failed(forms) ||
        includeUnreleased &&
            ref.watch(previewShardProvider(PreviewShard.modules)).hasError;
  }

  static bool _failed(AsyncValue<OperatorFormsData> forms) {
    final error = forms.error;
    return error != null &&
        !(error is PackUnavailableFailure &&
            error.reason == PackUnavailableReason.notPublished);
  }

  /// Another class of the same operator takes this one's place: back leaves
  /// the operator and does not go through its classes.
  void _openClass(String operatorId) =>
      openInWorkspace(context, '/operators/$operatorId', paneOpen: true);

  // -------------------------------------------------------------------------
  // Favorite
  // -------------------------------------------------------------------------

  /// The shared favourites save at once and every screen marking them
  /// follows. A form's star is its operator's, as in the list.
  Future<void> _toggleFavorite() async {
    final operator = _operator;
    if (operator == null) {
      return;
    }
    try {
      await ref.read(operatorFavoritesProvider.notifier).toggle(_baseId);
    } catch (_) {
      if (mounted) {
        showNexusMessage(
          context,
          ref.read(i18nProvider).t('operatorDetail.messages.favoriteFailed'),
        );
      }
    }
  }

  // -------------------------------------------------------------------------
  // Plan
  // -------------------------------------------------------------------------

  /// `saveUserPlanSelection([...ids, id])`; already-added operators are a
  /// no-op (the button is disabled).
  Future<void> _addToPlan() async {
    final operator = _operator;
    if (operator == null || _inPlan || _addingToPlan) {
      return;
    }
    final i18n = ref.read(i18nProvider);
    setState(() => _addingToPlan = true);
    final service = ref.read(userDataServiceProvider);
    try {
      final plan = await service.getUserPlan();
      final ids = await service.saveUserPlanSelection([
        ...plan.selectedOperatorIds,
        if (!plan.selectedOperatorIds.contains(operator.id)) operator.id,
      ]);
      if (!mounted) {
        return;
      }
      setState(() => _inPlan = ids.contains(operator.id));
      showNexusMessage(
        context,
        i18n.t('rd.operators.detail.added'),
        type: NexusMessageType.success,
      );
    } catch (error) {
      if (mounted) {
        showNexusMessage(
          context,
          '${i18n.t('rd.operators.detail.addFailed')} $error',
          type: NexusMessageType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _addingToPlan = false);
      }
    }
  }

  void _openPlan() {
    final operator = _operator;
    if (operator != null) {
      context.push('/plan/${operator.id}');
    }
  }

  // -------------------------------------------------------------------------
  // Links
  // -------------------------------------------------------------------------

  /// The page pushes, so back returns to this operator; the pane is the
  /// route itself, like a pick in the list next to it.
  void _openOperator(String operatorId) {
    final path = '/operators/$operatorId';
    if (_compact) {
      context.push(path);
    } else {
      openInWorkspace(context, path, paneOpen: true);
    }
  }

  /// Whether a tool is there to link to: its route exists only then.
  bool _hasTool(NexusTool target) => ref
      .watch(nexusToolsProvider)
      .any((tool) => tool.id == target.id && tool.available);

  void _openStage(String stageId) {
    context.push(StagesScreen.detailPath(stageId));
  }

  /// Opens the first full portrait the image source has. Looked up before
  /// the viewer opens: the source lacks the art of the newest operators, and
  /// a viewer with nothing in it would be a dead end.
  Future<void> _openPortrait(OperatorDetail operator) async {
    if (_openingPortrait) {
      return;
    }
    final i18n = ref.read(i18nProvider);
    final images = ref.read(imageCacheServiceProvider);
    setState(() => _openingPortrait = true);
    String? found;
    for (final id in operatorPortraitCardIds(operator)) {
      try {
        final image = await images.resolve(
          ImageRequest(kind: CachedImageKind.portraitCard, id: id),
        );
        if (image.isReady) {
          found = id;
          break;
        }
      } catch (_) {
        // The next art, or the message below.
      }
    }
    if (!mounted) {
      return;
    }
    setState(() => _openingPortrait = false);
    if (_operator?.id != operator.id) {
      // Another operator was picked while the art loaded.
      return;
    }
    if (found == null) {
      showNexusMessage(
        context,
        i18n.t('rd.operators.detail2.portrait.missing'),
      );
      return;
    }
    // The viewer resolves the id again, from the cache this time.
    showRdImageViewer(
      context,
      kind: CachedImageKind.portraitCard,
      id: found,
      title: operator.name,
      closeLabel: i18n.t('common.close'),
    );
  }

  // -------------------------------------------------------------------------
  // Term sheet
  // -------------------------------------------------------------------------

  void _openTerm(String key, String label) {
    final description = _terms[key];
    if (description == null || description.isEmpty) {
      return;
    }
    showOperatorTermSheet(
      context: context,
      terms: _terms,
      termKey: key,
      label: label,
      i18n: ref.read(i18nProvider),
    );
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final loaded = _operator;

    if (loaded == null) {
      return _buildState(i18n);
    }

    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final operator =
        withShownModules(loaded, includeUnreleased: includeUnreleased);
    final reserve = _origin == OperatorOrigin.reserve;
    final isForm = _origin == OperatorOrigin.form;
    final forms = ref.watch(operatorFormsProvider);
    final extras = _extrasOf(forms.valueOrNull);
    final classes = _classes(extras);
    final ahead = [
      for (final source
          in _versionSources(includeUnreleased: includeUnreleased))
        ref.watch(operatorFormsOfProvider(source)),
    ];
    final versions = _versions(
      extras,
      ahead.map((forms) => forms.valueOrNull).nonNulls,
      includeUnreleased: includeUnreleased,
    );

    final sections = _sections(operator);
    final section = sections.contains(_section) ? _section : sections.first;
    ref.watch(operatorSectionsProvider);
    final extraSections = _extraSections(operator);
    OperatorSection? extra;
    for (final entry in extraSections) {
      if (entry.id == _extraSectionId) {
        extra = entry;
      }
    }
    final isFavorite =
        ref.watch(operatorFavoritesProvider).valueOrNull?.contains(_baseId) ??
            false;
    final recruitLink = _hasTool(recruitTool);
    // The calculator counts with the region's own operators only.
    final dpsLink = _origin == OperatorOrigin.released &&
        _hasTool(dpsTool) &&
        dpsModesOf(operator).isNotEmpty;
    final related = relatedOperators(
      operator,
      _allOperators,
      includeUnreleased: includeUnreleased,
    );
    final favoriteButton = reserve
        ? null
        : _FavoriteButton(
            favorite: isFavorite,
            tooltip: i18n.t('rd.operators.detail.favorite'),
            size: _compact ? 44 : 36,
            // A bare icon in the app bar; a boxed button in the pane hero.
            filled: !_compact,
            onPressed: _toggleFavorite,
          );
    final owned =
        ref.watch(accountProfileProvider).valueOrNull?.operator(operator.id);
    final obtain = ref.watch(operatorObtainFlagsProvider);
    final hero = _HeroCard(
      operator: operator,
      i18n: i18n,
      compact: _compact,
      // The game has none of a reserve operator: the field then holds the
      // text of its trait, which the page shows as such, or a placeholder.
      quote: reserve ? '' : operator.quote,
      portraitBusy: _openingPortrait,
      onPortraitTap: () => _openPortrait(operator),
      recruitOnly: obtain.recruitOnly.contains(operator.id),
      limited: operator.facets.limited || obtain.limited.contains(operator.id),
      onRecruitTap: recruitLink
          ? () => context.push(recruitLookupPath(operator.id))
          : null,
      onDpsTap:
          dpsLink ? () => context.push(dpsOperatorPath(operator.id)) : null,
      owned: owned == null
          ? null
          : [
              i18n.t('account.owned'),
              'E${owned.elite} Lv.${owned.level}',
              i18n.t('account.operator.potential', {
                'value': owned.potential + 1,
              }),
              if (owned.maxMastery > 0)
                i18n.t('account.operator.mastery', {
                  'value': owned.maxMastery,
                })
              else if (owned.skillLevels.isNotEmpty)
                i18n.t('account.operator.skill', {
                  'value': owned.skillLevels.first,
                }),
            ].join(' · '),
      // Phones keep the favorite in the app bar; the pane has no bar, so
      // its hero carries the favorite and the button closing the pane.
      trailing: _compact
          ? null
          : [
              if (favoriteButton != null) favoriteButton,
              RdIconButton(
                icon: Icons.close,
                tooltip: i18n.t('common.close'),
                onPressed: widget.onBack,
                size: 36,
                iconSize: 18,
              ),
            ],
    );
    final header = [
      hero,
      if (reserve) OperatorReserveNote(i18n: i18n),
      if (classes.length > 1)
        OperatorClassSwitch(
          classes: classes,
          selected: operator.id,
          i18n: i18n,
          compact: _compact,
          onSelect: _openClass,
          unlockStages: [
            for (final id in _lookup?.unlockStageIds ?? const <String>[])
              if (_stageCodes[id] case final code?) (id, code),
          ],
          onStageTap: _openStage,
        ),
      if (versions.isNotEmpty)
        OperatorVersionLinks(
          operators: versions,
          i18n: i18n,
          onSelect: (other) => _openOperator(other.id),
        ),
      if (_lacksExtras(forms, ahead, includeUnreleased: includeUnreleased))
        OperatorExtrasFailed(i18n: i18n, onRetry: _retryExtras),
    ];
    final background = _compact ? RdColors.bg : RdColors.surface1;
    final tabs = _DetailTabs(
      key: const ValueKey('detail-tabs'),
      semanticLabel: i18n.t('rd.operators.detail.sections'),
      background: background,
      selected: extra?.id ?? section.name,
      tabs: [
        for (final entry in sections)
          (entry.name, i18n.t('operatorDetail.sections.${entry.name}')),
        for (final entry in extraSections) (entry.id, i18n.t(entry.titleKey)),
      ],
      onChanged: (id) => setState(() {
        _extraSectionId = null;
        for (final entry in sections) {
          if (entry.name == id) {
            _section = entry;
            return;
          }
        }
        _extraSectionId = id;
      }),
    );
    // Only the open section is built, so a registry section loads its data
    // when its tab is first opened.
    final panel = extra != null
        ? KeyedSubtree(
            key: ValueKey('panel-${extra.id}'),
            child: Builder(
              builder: (context) => extra!.builder(
                context,
                OperatorSectionContext(
                  operator: operator,
                  i18n: i18n,
                  compact: _compact,
                  onTermTap: _openTerm,
                  baseId: isForm ? _baseId : null,
                ),
              ),
            ),
          )
        : KeyedSubtree(
            key: ValueKey('panel-${section.name}'),
            child: _buildPanel(operator, section, i18n),
          );
    final actions = _PlanActions(
      inPlan: _inPlan,
      busy: _addingToPlan,
      compact: _compact,
      i18n: i18n,
      onAdd: _addToPlan,
      onOpen: _openPlan,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Phones and the pane use their whole width; a tablet page centres
        // an 860px column.
        final side =
            _compact ? math.max(16.0, (constraints.maxWidth - 860) / 2) : 20.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_compact)
              _PageBar(
                name: operator.name,
                backTooltip: i18n.t('common.back'),
                onBack: widget.onBack,
                favorite: favoriteButton,
              ),
            Expanded(
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverPadding(
                    padding:
                        EdgeInsets.fromLTRB(side, _compact ? 14 : 20, side, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 14,
                        children: header,
                      ),
                    ),
                  ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _StickyTabsDelegate(
                      background: background,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: side),
                        child: tabs,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      side,
                      14,
                      side,
                      related.isEmpty ? 24 : 14,
                    ),
                    sliver: SliverToBoxAdapter(child: panel),
                  ),
                  if (related.isNotEmpty)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(side, 0, side, 24),
                      sliver: SliverToBoxAdapter(
                        child: OperatorRelatedBlock(
                          branch: operator.branch,
                          operators: related,
                          i18n: i18n,
                          onSelect: (other) => _openOperator(other.id),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Sticky plan actions under the scrolling detail.
            if (!reserve)
              Container(
                padding: _compact
                    ? EdgeInsets.fromLTRB(side, 10, side, 10)
                    : const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: const BoxDecoration(
                  color: RdColors.surface1,
                  border: Border(top: BorderSide(color: RdColors.border)),
                ),
                child: SafeArea(top: false, child: actions),
              ),
          ],
        );
      },
    );
  }

  Widget _buildPanel(
    OperatorDetail operator,
    DetailSection section,
    NexusI18n i18n,
  ) {
    switch (section) {
      case DetailSection.stats:
        return OperatorStatsPanel(
          operator: operator,
          i18n: i18n,
          elite: _elite,
          level: _level,
          compact: _compact,
          bonus: _bonus,
          onBonusChanged: (value) => setState(() => _bonus = value),
          onEliteChanged: (value) => setState(() {
            _elite = value;
            _level = math.min(_level, _maxLevel(operator));
            _normalizeSelection();
          }),
          onLevelChanged: (value) => setState(() => _level = value),
        );
      case DetailSection.abilities:
        return OperatorAbilitiesPanel(
          operator: operator,
          i18n: i18n,
          eliteTab: _abilitiesEliteTab,
          compact: _compact,
          onEliteTabChanged: (value) =>
              setState(() => _abilitiesEliteTab = value),
          onTermTap: _openTerm,
        );
      case DetailSection.tokens:
        return _buildTokensPanel(operator, i18n);
      case DetailSection.potentials:
        return OperatorPotentialsPanel(
          potentials: buildPotentials(operator, i18n),
        );
      case DetailSection.modules:
        return OperatorModulesPanel(
          operator: operator,
          i18n: i18n,
          typeIcons: _moduleTypeIcons,
          equipIcons: _moduleEquipIcons,
          onTermTap: _openTerm,
          compact: _compact,
          stageCodes: _stageCodes,
          onStageTap: _openStage,
          onMissionsTap: _hasTool(modulesTool)
              // It lists the missions of all classes under the operator.
              ? () => context.push(modulesOperatorPath(_baseId))
              : null,
        );
      case DetailSection.skills:
        return OperatorSkillsPanel(
          operator: operator,
          i18n: i18n,
          selectedSkill: _selectedSkill(operator),
          selectedLevel: _selectedSkillLevel,
          skillIcons: _skillIcons,
          compact: _compact,
          onSkillSelected: (id) => setState(() {
            if (id != _selectedSkillId) {
              _selectedSkillId = id;
              _selectedSkillLevel = 1;
            }
          }),
          onLevelChanged: (value) =>
              setState(() => _selectedSkillLevel = value),
          onTermTap: _openTerm,
        );
    }
  }

  /// The summon follows the operator's elite, level and skill display level,
  /// each limited to what the summon has; changes write them back.
  Widget _buildTokensPanel(OperatorDetail operator, NexusI18n i18n) {
    final token = _selectedToken(operator)!;
    final caps = token.detail.eliteCaps;
    final elite = caps.isEmpty ? 0 : math.min(_elite, caps.length - 1);
    final maxLevel = elite < caps.length ? math.max(1, caps[elite]) : 1;
    final skill = _selectedTokenSkill(token.detail);
    final skillLevels = math.max(1, skill?.levels.length ?? 1);
    return OperatorTokensPanel(
      operator: operator,
      token: token,
      i18n: i18n,
      elite: elite,
      level: _level.clamp(1, maxLevel),
      selectedSkill: skill,
      skillLevel: _selectedSkillLevel.clamp(1, skillLevels),
      skillIcons: _skillIcons,
      compact: _compact,
      onTokenSelected: (id) => setState(() {
        if (id != _selectedTokenId) {
          _selectedTokenId = id;
          _selectedTokenSkillId = null;
        }
      }),
      onEliteChanged: (value) => setState(() {
        _elite = math.min(value, math.max(0, operator.eliteCaps.length - 1));
        _level = math.min(_level, _maxLevel(operator));
        _normalizeSelection();
      }),
      onLevelChanged: (value) =>
          setState(() => _level = math.min(value, _maxLevel(operator))),
      onSkillSelected: (id) => setState(() => _selectedTokenSkillId = id),
      onSkillLevelChanged: (value) =>
          setState(() => _selectedSkillLevel = value),
      onTermTap: _openTerm,
    );
  }

  Widget _buildState(NexusI18n i18n) {
    final String title;
    final String message;
    Widget? action;
    final RdStateKind kind;
    if (_isLoading) {
      kind = RdStateKind.loading;
      title = i18n.t('operatorDetail.states.loadingTitle');
      message = i18n.t('operatorDetail.states.loadingDescription');
    } else if (_errorMessage.isNotEmpty) {
      kind = RdStateKind.error;
      title = i18n.t('operatorDetail.states.errorTitle');
      message = _errorMessage;
      action = RdButton(
        label: i18n.t('kit.retry'),
        variant: RdButtonVariant.tonal,
        onPressed: _retryExtras,
      );
    } else {
      kind = RdStateKind.empty;
      title = i18n.t('operatorDetail.states.notFoundTitle');
      message = i18n.t('operatorDetail.states.notFoundDescription');
      action = SizedBox(
        height: _compact ? 48 : 44,
        child: FilledButton(
          key: const Key('operator-detail-back-to-list'),
          style: FilledButton.styleFrom(
            backgroundColor: RdColors.accent,
            foregroundColor: RdColors.onAccent,
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 22),
            textStyle: TextStyle(
              fontSize: _compact ? 15 : 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: () => context.go('/operators'),
          child: Text(i18n.t('operatorDetail.states.backToList')),
        ),
      );
    }

    final body = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Semantics(
            liveRegion: kind != RdStateKind.empty,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (kind == RdStateKind.loading) ...[
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: RdColors.accent,
                      backgroundColor: RdColors.accentSoft,
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    height: 1.4,
                    fontWeight: FontWeight.w700,
                    color: RdColors.text,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: RdColors.muted,
                  ),
                ),
                if (action != null) ...[const SizedBox(height: 12), action],
              ],
            ),
          ),
        ),
      ),
    );
    if (!_compact) {
      return body;
    }
    // Keep a back button on phones so the page is never a dead end.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: const BoxDecoration(
            color: RdColors.header,
            border: Border(bottom: BorderSide(color: RdColors.line)),
          ),
          child: SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.centerLeft,
              child: RdIconButton(
                icon: Icons.chevron_left,
                tooltip: i18n.t('common.back'),
                onPressed: widget.onBack,
                size: 44,
                iconSize: 22,
                iconColor: RdColors.text,
              ),
            ),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}

class _StickyTabsDelegate extends SliverPersistentHeaderDelegate {
  const _StickyTabsDelegate({required this.child, required this.background});

  final Widget child;

  /// The scroll view's background, so pinned tabs hide what scrolls under.
  final Color background;

  static const _height = _DetailTabs.height + 8;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(
      color: background,
      child: Align(alignment: Alignment.bottomCenter, child: child),
    );
  }

  @override
  bool shouldRebuild(_StickyTabsDelegate oldDelegate) =>
      oldDelegate.child != child || oldDelegate.background != background;
}

// ---------------------------------------------------------------------------
// App bar / hero / tabs / actions
// ---------------------------------------------------------------------------

/// App bar of the detail page: back, the operator name, favorite.
class _PageBar extends StatelessWidget {
  const _PageBar({
    required this.name,
    required this.backTooltip,
    required this.onBack,
    required this.favorite,
  });

  final String name;
  final String backTooltip;
  final VoidCallback onBack;

  /// Null for an operator that cannot be marked.
  final Widget? favorite;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      decoration: const BoxDecoration(
        color: RdColors.surface1,
        border: Border(bottom: BorderSide(color: RdColors.hairline)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            RdIconButton(
              icon: Icons.chevron_left,
              tooltip: backTooltip,
              onPressed: onBack,
              filled: false,
              iconSize: 22,
              iconColor: RdColors.text,
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RdText.mobileTitle,
              ),
            ),
            if (favorite != null) favorite!,
          ],
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({
    required this.favorite,
    required this.tooltip,
    required this.onPressed,
    this.size = 40,
    this.filled = true,
  });

  final bool filled;
  final bool favorite;
  final String tooltip;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return RdIconButton(
      icon: favorite ? Icons.star : Icons.star_border,
      tooltip: tooltip,
      onPressed: onPressed,
      size: size,
      filled: filled,
      toggled: favorite,
      iconSize: 20,
      iconColor: RdColors.rarity,
    );
  }
}

/// Underlined section tabs right under the hero: equal widths while every
/// label fits its share at full size, else a strip that scrolls sideways.
class _DetailTabs extends StatelessWidget {
  const _DetailTabs({
    required this.tabs,
    required this.selected,
    required this.onChanged,
    required this.semanticLabel,
    required this.background,
    super.key,
  });

  static const height = 42.0;
  static const _minTabWidth = 56.0;

  /// The space a tab keeps on each side of its label when widths are equal.
  static const _equalPadding = 4.0;

  /// The space beside a label in the scrolling strip, and the least one with
  /// which the tabs still stand side by side without scrolling.
  static const _scrollPadding = 14.0;
  static const _tightPadding = 6.0;

  /// A label's style; the selected tab's weight is the wider one.
  static TextStyle _labelStyle({required bool selected}) => TextStyle(
        fontSize: 14,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        color: selected ? RdColors.text : RdColors.text3,
      );

  /// The width of each label, as wide as when it is selected.
  List<double> _labelWidths(BuildContext context) {
    final style =
        DefaultTextStyle.of(context).style.merge(_labelStyle(selected: true));
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    try {
      return [
        for (final (_, label) in tabs)
          (painter
                ..text = TextSpan(text: label, style: style)
                ..layout())
              .width
              .ceilToDouble(),
      ];
    } finally {
      painter.dispose();
    }
  }

  /// Each tab's id and label.
  final List<(String, String)> tabs;
  final String selected;
  final ValueChanged<String> onChanged;
  final String semanticLabel;

  /// What the tabs lie on.
  final Color background;

  List<Widget> _tabs({required double padding, bool scrolling = false}) => [
        for (final (id, label) in tabs)
          _DetailTab(
            key: ValueKey('detail-tab-$id'),
            label: label,
            selected: id == selected,
            padding: padding,
            scrolling: scrolling,
            onTap: () => onChanged(id),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      child: Container(
        height: height,
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: RdColors.border)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final share = width / math.max(1, tabs.length);
            final labels = _labelWidths(context);
            final widest = labels.fold(0.0, math.max);
            if (share >= _minTabWidth && widest <= share - _equalPadding * 2) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final tab in _tabs(padding: _equalPadding))
                    Expanded(child: tab),
                ],
              );
            }
            // Labels of different lengths: each tab as wide as its own.
            final free = width - labels.fold(0.0, (sum, label) => sum + label);
            final padding = free / (math.max(1, tabs.length) * 2);
            if (padding >= _tightPadding) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, tab)
                      in _tabs(padding: _equalPadding).indexed)
                    SizedBox(width: labels[index] + padding * 2, child: tab),
                ],
              );
            }
            return RdScrollStrip(
              scrollKey: const ValueKey('detail-tabs-scroll'),
              background: background,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _tabs(padding: _scrollPadding, scrolling: true),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DetailTab extends StatelessWidget {
  const _DetailTab({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.padding,
    this.scrolling = false,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// The space on each side of the label.
  final double padding;

  /// In the scrolling strip: as wide as its label, and a tap brings the
  /// whole tab into view.
  final bool scrolling;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: 1,
      style: _DetailTabs._labelStyle(selected: selected),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: () {
          if (scrolling) {
            Scrollable.ensureVisible(
              context,
              alignment: 0.5,
              duration: const Duration(milliseconds: 200),
            );
          }
          onTap();
        },
        child: Container(
          height: _DetailTabs.height,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: padding),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 2,
                color: selected ? RdColors.accent : Colors.transparent,
              ),
            ),
          ),
          child:
              scrolling ? text : FittedBox(fit: BoxFit.scaleDown, child: text),
        ),
      ),
    );
  }
}

/// Compact horizontal hero: the portrait (a tap opens the full art) on the
/// left; name with code name and the unreleased badge, rarity and chips on
/// the right; under them how the operator is obtained, the quote on one
/// line and the base / term tags.
class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.operator,
    required this.i18n,
    required this.compact,
    required this.quote,
    required this.onPortraitTap,
    this.portraitBusy = false,
    this.recruitOnly = false,
    this.limited = false,
    this.onRecruitTap,
    this.onDpsTap,
    this.trailing,
    this.owned,
  });

  final OperatorDetail operator;
  final NexusI18n i18n;
  final bool compact;

  /// Empty for an operator without one.
  final String quote;

  /// Opens the full portrait.
  final VoidCallback onPortraitTap;

  /// The full portrait is being looked up.
  final bool portraitBusy;

  /// Only recruitment gives the operator.
  final bool recruitOnly;

  /// Only limited or collaboration banners give the operator.
  final bool limited;

  /// Opens the recruitment calculator on this operator; null while the
  /// calculator is not available (the badge is then plain).
  final VoidCallback? onRecruitTap;

  /// Opens the DPS calculator with this operator; null for one it does not
  /// count and while it is not available.
  final VoidCallback? onDpsTap;

  /// The imported account's training of the operator, if it is owned.
  final String? owned;

  /// Buttons at the end of the name row (pane: favorite and close).
  final List<Widget>? trailing;

  @override
  Widget build(BuildContext context) {
    final source = operator.unreleasedSource;
    final facets = operator.facets;
    final codename = operator.codename.trim();
    final position = switch (facets.position) {
      'MELEE' || 'RANGED' => i18n.t(
          'rd.operators.detail2.position.${facets.position}',
        ),
      _ => null,
    };
    final name = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          header: true,
          child: Text(
            operator.name,
            style: compact ? RdText.mobileTitle : RdText.pageTitle,
          ),
        ),
        // The code name, where the region writes the name in its own script.
        if (codename.isNotEmpty && codename != operator.name)
          Text(
            codename,
            key: const Key('operator-detail-codename'),
            style: TextStyle(
              fontSize: compact ? 13 : 14,
              letterSpacing: 0.2,
              color: RdColors.text3,
            ),
          ),
        // Never truncated: it wraps under a long name instead.
        if (source != null)
          UnreleasedBadge(
            key: const Key('operator-detail-unreleased'),
            label: unreleasedLabel(i18n, source),
            tooltip: unreleasedDescription(i18n, source),
          ),
      ],
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: name,
              ),
            ),
            if (trailing != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: trailing!,
              ),
          ],
        ),
        Text(
          '★' * operator.rarity,
          style: TextStyle(
            fontSize: compact ? 13 : 14,
            height: 1,
            letterSpacing: 0.4,
            color: RdColors.rarity,
          ),
        ),
        if (owned != null)
          RdPill(
            key: const Key('operator-detail-owned'),
            label: owned!,
            color: RdColors.accentSoft,
            textColor: RdColors.accentText,
          ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final team in operator.teams)
              OpChip.text(team, kind: OpChipKind.team),
            for (final nation in operator.nations)
              OpChip.text(nation, kind: OpChipKind.nation),
            for (final group in operator.groups)
              OpChip.text(group, kind: OpChipKind.group),
            OpChip.text(
              i18n.profession(operator.profession),
              kind: OpChipKind.prof,
            ),
            OpChip.text(operator.branch, kind: OpChipKind.branch),
            if (position != null)
              OpChip.text(
                position,
                kind: OpChipKind.branch,
                key: const Key('operator-detail-position'),
              ),
          ],
        ),
      ],
    );
    final obtain = facets.obtainApproach.trim();
    final obtainRow = obtain.isEmpty &&
            !facets.recruitable &&
            !recruitOnly &&
            !facets.kernel &&
            !limited
        ? null
        : Wrap(
            key: const Key('operator-detail-obtain'),
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                i18n.t('rd.operators.detail2.obtain.label'),
                style: const TextStyle(fontSize: 12, color: RdColors.text3),
              ),
              // The game's own line, in the language of the region it is
              // from.
              if (obtain.isNotEmpty)
                Text(
                  obtain,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    color: RdColors.text2,
                  ),
                ),
              if (facets.recruitable || recruitOnly)
                _ObtainBadge(
                  key: const Key('operator-detail-recruit'),
                  label: i18n.t(
                    recruitOnly
                        ? 'rd.operators.list2.obtain.recruitOnly'
                        : 'rd.operators.detail2.obtain.recruit',
                  ),
                  tooltip: onRecruitTap == null
                      ? null
                      : i18n.t('rd.operators.detail2.obtain.recruitOpen'),
                  onTap: onRecruitTap,
                ),
              if (facets.kernel)
                _ObtainBadge(
                  key: const Key('operator-detail-kernel'),
                  label: i18n.t('rd.operators.detail2.obtain.kernel'),
                ),
              if (limited)
                _ObtainBadge(
                  key: const Key('operator-detail-limited'),
                  label: i18n.t('rd.operators.detail2.obtain.limited'),
                  caution: true,
                ),
            ],
          );
    final tags = [
      if (operator.tags.isNotEmpty)
        Semantics(
          container: true,
          label: i18n.t('operatorDetail.labels.baseTags'),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final tag in operator.tags) OpChip.text(tag)],
          ),
        ),
      if (operator.baTags.isNotEmpty)
        Semantics(
          container: true,
          label: i18n.t('operatorDetail.labels.termTags'),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in operator.baTags)
                OpChip.text(tag, kind: OpChipKind.ba),
            ],
          ),
        ),
    ];
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _HeroPortrait(
              operator: operator,
              size: compact ? 104 : 112,
              tooltip: i18n.t('rd.operators.detail2.portrait.open'),
              busy: portraitBusy,
              onTap: onPortraitTap,
            ),
            SizedBox(width: compact ? 14 : 16),
            Expanded(child: info),
          ],
        ),
        if (obtainRow != null) obtainRow,
        if (quote.isNotEmpty) _QuoteLine(quote),
        ...tags,
        if (onDpsTap != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdButton(
              key: const Key('operator-detail-dps'),
              label: i18n.t('dps.tool.title'),
              icon: dpsTool.icon,
              variant: RdButtonVariant.tonal,
              height: compact ? 44 : 36,
              onPressed: onDpsTap,
            ),
          ),
      ],
    );
    if (compact) {
      return content;
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RdColors.surface2,
        borderRadius: BorderRadius.circular(RdRadii.card),
        border: Border.all(color: RdColors.hairline),
      ),
      child: content,
    );
  }
}

/// The hero's portrait as a button that opens the full art; the corner mark
/// says it can be opened, and turns while the art is looked up.
class _HeroPortrait extends StatelessWidget {
  const _HeroPortrait({
    required this.operator,
    required this.size,
    required this.tooltip,
    required this.onTap,
    this.busy = false,
  });

  final OperatorDetail operator;
  final double size;
  final String tooltip;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: const Key('operator-detail-portrait'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Stack(
              children: [
                RdPortrait(
                  charId: operator.id,
                  name: operator.name,
                  size: size,
                  radius: 12,
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: RdColors.bg.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(RdRadii.chip),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.6,
                              color: RdColors.text,
                            ),
                          )
                        : const Icon(
                            Icons.zoom_out_map,
                            size: 14,
                            color: RdColors.text,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How the operator is obtained, as a chip; with [onTap] a link (the public
/// recruitment badge opens the calculator).
class _ObtainBadge extends StatelessWidget {
  const _ObtainBadge({
    required this.label,
    this.caution = false,
    this.tooltip,
    this.onTap,
    super.key,
  });

  final String label;
  final bool caution;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    if (onTap == null) {
      return OpChip.text(
        label,
        kind: caution ? OpChipKind.caution : OpChipKind.ba,
      );
    }
    final link = Semantics(
      link: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: OpChip(
            kind: OpChipKind.prof,
            children: [
              Text(label),
              const Icon(
                Icons.arrow_forward,
                size: 12,
                color: RdColors.accentText,
              ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? link : Tooltip(message: tooltip!, child: link);
  }
}

/// The operator's quote on one line; a tap shows the whole quote.
class _QuoteLine extends StatefulWidget {
  const _QuoteLine(this.quote);

  final String quote;

  @override
  State<_QuoteLine> createState() => _QuoteLineState();
}

class _QuoteLineState extends State<_QuoteLine> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expanded = !_expanded),
      child: Text(
        widget.quote,
        maxLines: _expanded ? null : 1,
        overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 13,
          height: 1.5,
          color: RdColors.text2,
        ),
      ),
    );
  }
}

class _PlanActions extends StatelessWidget {
  const _PlanActions({
    required this.inPlan,
    required this.busy,
    required this.compact,
    required this.i18n,
    required this.onAdd,
    required this.onOpen,
  });

  final bool inPlan;
  final bool busy;
  final bool compact;
  final NexusI18n i18n;
  final VoidCallback onAdd;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final height = compact ? 48.0 : 44.0;
    final add = inPlan
        ? Semantics(
            button: true,
            enabled: false,
            child: Container(
              key: const Key('operator-detail-in-plan'),
              height: height,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: RdColors.successFill,
                borderRadius: BorderRadius.circular(RdRadii.control),
                border: Border.all(color: RdColors.success),
              ),
              child: Text(
                i18n.t('rd.operators.detail.inPlan'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.success,
                ),
              ),
            ),
          )
        : RdButton(
            key: const Key('operator-detail-add-to-plan'),
            label: i18n.t('rd.operators.detail.addToPlan'),
            variant: RdButtonVariant.primary,
            height: height,
            expand: true,
            busy: busy,
            onPressed: onAdd,
          );
    final open = Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RdRadii.control),
        side: const BorderSide(color: RdColors.border),
      ),
      child: InkWell(
        key: const Key('operator-detail-open-plan'),
        borderRadius: BorderRadius.circular(RdRadii.control),
        onTap: onOpen,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Text(
            i18n.t('common.openPlan'),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: RdColors.text,
            ),
          ),
        ),
      ),
    );
    return Row(
      spacing: 8,
      children: [Expanded(child: add), open],
    );
  }
}

// ---------------------------------------------------------------------------
// Term sheet
// ---------------------------------------------------------------------------

/// Term explanation: a bottom sheet on phones, a dialog near the top on
/// wider layouts. Terms inside the description open in place.
Future<void> showOperatorTermSheet({
  required BuildContext context,
  required Map<String, String> terms,
  required String termKey,
  required String label,
  required NexusI18n i18n,
}) {
  final compact = context.rdLayout == RdLayout.compact;
  final content = _TermContent(
    terms: terms,
    initialKey: termKey,
    initialLabel: label,
    i18n: i18n,
    compact: compact,
  );
  final height = MediaQuery.sizeOf(context).height;
  return showRdSheet<void>(
    context: context,
    barrierLabel: i18n.t('common.close'),
    sheetMaxHeight: height * 0.65,
    dialogMaxHeight: height * 0.7,
    dialogAlignment: const Alignment(0, -0.6),
    dialogPadding: const EdgeInsets.all(24),
    builder: (context) => content,
  );
}

class _TermContent extends StatefulWidget {
  const _TermContent({
    required this.terms,
    required this.initialKey,
    required this.initialLabel,
    required this.i18n,
    required this.compact,
  });

  final Map<String, String> terms;
  final String initialKey;
  final String initialLabel;
  final NexusI18n i18n;
  final bool compact;

  @override
  State<_TermContent> createState() => _TermContentState();
}

class _TermContentState extends State<_TermContent> {
  late String _label = widget.initialLabel;
  late String _description = widget.terms[widget.initialKey] ?? '';

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final radius = compact
        ? const BorderRadius.vertical(top: Radius.circular(RdRadii.sheet))
        : BorderRadius.circular(RdRadii.sheet);
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        label: _label,
        explicitChildNodes: true,
        child: Container(
          key: const ValueKey('term-drawer'),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: compact
                ? const Border(top: BorderSide(color: RdColors.hairline))
                : Border.all(color: RdColors.hairline),
            color: RdColors.surface2,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  compact ? 16 : 20,
                  compact ? 12 : 18,
                  compact ? 16 : 20,
                  compact ? 28 : 22,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact) ...[
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: RdColors.white20,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Text(
                                widget.i18n
                                    .t('operatorDetail.labels.termSheet'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  letterSpacing: 1.4,
                                  color: RdColors.muted,
                                ),
                              ),
                              Text(
                                _label,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: RdColors.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        RdIconButton(
                          icon: Icons.close,
                          tooltip: widget.i18n.t('common.close'),
                          size: compact ? 44 : 40,
                          filled: false,
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 12 : 10),
                    RichTextContent(
                      // Base skill terms mark their words with `cc` tags.
                      segments: parseRichMarkup(
                        _description,
                        highlightFamilies: const {'ba', 'cc'},
                      ),
                      style: TextStyle(
                        fontSize: compact ? 15 : 14,
                        height: 1.75,
                        color: RdColors.body,
                      ),
                      onTermTap: (key, label) {
                        final next = widget.terms[key];
                        if (next == null || next.isEmpty) {
                          return;
                        }
                        setState(() {
                          _label = label;
                          _description = next;
                        });
                        SemanticsService.announce(
                          label,
                          Directionality.of(context),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
