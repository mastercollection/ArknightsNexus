import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/shell.dart' show NexusSection;
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/item.dart';
import '../../domain/level_ref.dart';
import '../../domain/packs/preview.dart';
import '../../domain/region_reference.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/item_service.dart';
import '../../services/normalizers/stage_rune_applier.dart';
import '../../services/operator_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemies_tool.dart';
import '../events/events_tool.dart';
import '../modules/modules_providers.dart';
import '../modules/modules_tool.dart';
import '../operators/operators_common.dart';
import '../shared/app_prefs.dart';
import '../shared/number_format.dart';
import '../shared/preview_content.dart';
import '../shared/region_snapshot_providers.dart';
import '../sim/sim_tool.dart';
import '../stories/stories_providers.dart';
import '../stories/stories_tool.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'stage_ahead.dart';
import 'stage_annihilation_card.dart';
import 'stage_enemy_view.dart';
import 'stage_format.dart';
import 'stage_legend.dart';
import 'stage_map_preview.dart';
import 'stage_player.dart';
import 'stage_providers.dart';
import 'stage_rewards_card.dart';
import 'stage_section.dart';

sealed class StageViewSource {
  const StageViewSource();
}

/// A stage of the region's stage table.
final class StageSource extends StageViewSource {
  const StageSource(this.stageId);

  final String stageId;
}

/// Any level file (a mode's operation, a contract map, a paradox simulation).
final class LevelSource extends StageViewSource {
  const LevelSource(this.ref);

  final LevelRef ref;
}

/// Everything the stage page shows under the app shell: header, numbers,
/// the rules of the difficulty, rewards, map with playback, enemies. It
/// changes no route itself: rewards, enemies, the stage's event and the
/// placement simulator open over it, the tools once they are available.
///
/// A [StageSource] gives the stage page: briefing and rewards from the
/// stage table, the map from the stage's level file, fetched when the page
/// opens. A [LevelSource] shows the battle of a level file alone, without
/// what only the stage table knows (sanity cost, rewards, variants).
///
/// A stage the region does not have yet is shown as a region ahead has it,
/// while the user includes unreleased content: marked as such, without drop
/// rates and without the ways to the tools that plan with the region's own
/// stages.
class StageDetailBody extends ConsumerStatefulWidget {
  const StageDetailBody({
    required this.source,
    required this.onBack,
    this.onVariant,
    this.lead,
    super.key,
  });

  /// Another stage or level file reloads the page; another code or title
  /// of the same level only changes the heading.
  final StageViewSource source;

  /// The header's back button.
  final VoidCallback onBack;

  /// A variant chip was picked (the variant's stage id). Null hides the chips.
  final ValueChanged<String>? onVariant;

  /// What the host has to say about the battle, above everything else under
  /// the header.
  final Widget? lead;

  @override
  ConsumerState<StageDetailBody> createState() => _StageDetailBodyState();
}

class _StageDetailBodyState extends ConsumerState<StageDetailBody> {
  List<StageSummary> _stages = const [];
  StageSummary? _stage;

  /// The code of the region ahead that [_stage] and [_stages] are from; null
  /// for the region's own.
  String? _aheadSource;
  StageDetail? _detail;

  /// Whether the stage list is still being read; a level has none to wait
  /// for.
  bool _isLoading = true;
  String _errorMessage = '';
  bool _missingLevel = false;
  String _levelError = '';
  Map<String, ItemEntry> _items = const {};
  Map<String, String> _operatorNames = const {};
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    ref.listenManual(regionProvider, (_, __) => unawaited(_load()));
    ref.listenManual(
      dataRevisionProvider,
      (_, __) => unawaited(_load(keep: true)),
    );
    ref.listenManual(includeUnreleasedProvider, (_, __) {
      if (widget.source is StageSource &&
          (_stage == null || _aheadSource != null)) {
        unawaited(_load(keep: true));
      }
    });
    unawaited(_load());
  }

  @override
  void didUpdateWidget(StageDetailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A host builds a new source on every build, and a level's code and
    // title may arrive after the page opened: only another stage or level
    // file reloads, so the playback is not reset for a heading.
    if (!_sameBattle(oldWidget.source, widget.source)) {
      unawaited(_load());
    }
  }

  /// [keep] leaves what is shown in place while the same stage loads again,
  /// so that a sync does not restart the playback of a battle that did not
  /// change.
  Future<void> _load({bool keep = false}) async {
    final token = ++_loadToken;
    final region = ref.read(regionProvider);
    final service = ref.read(stageServiceProvider);
    final source = widget.source;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _levelError = '';
      if (!keep) {
        _missingLevel = false;
        _detail = null;
      }
      if (source is LevelSource) {
        // A stage shown before must not come back with a later source.
        _stages = const [];
        _stage = null;
        _aheadSource = null;
      }
    });
    switch (source) {
      case StageSource(:final stageId):
        try {
          var stages = await service.listStages(region);
          var stage =
              stages.where((stage) => stage.stageId == stageId).firstOrNull;
          String? aheadSource;
          if (stage == null && mounted && ref.read(includeUnreleasedProvider)) {
            final preview = await _shardAhead(region, PreviewShard.stages);
            if (preview.stage(stageId) case (final source, final found)?) {
              aheadSource = source;
              stage = found;
              stages = preview.bySource[source]!.stages;
            }
          }
          if (!mounted || token != _loadToken) {
            return;
          }
          setState(() {
            _stages = stages;
            _stage = stage;
            _aheadSource = aheadSource;
          });
          if (stage == null) {
            return;
          }
          unawaited(_loadLinks(token, ahead: aheadSource != null));
          await _loadDetail(token, () => service.stageDetail(region, stageId));
        } catch (error, stackTrace) {
          ref
              .read(appLoggerProvider)
              .warning('stage load failed', error, stackTrace);
          if (mounted && token == _loadToken) {
            setState(
              () => _errorMessage = failureText(ref.read(i18nProvider), error),
            );
          }
        } finally {
          if (mounted && token == _loadToken) {
            setState(() => _isLoading = false);
          }
        }
      case LevelSource(ref: final level):
        // Nothing of the stage table is shown, so it is not read.
        unawaited(_loadLinks(token, withItems: false));
        await _loadDetail(token, () => service.levelDetail(region, level));
    }
  }

  /// A shard of what the regions ahead have, kept while it loads: nothing
  /// else on the page may be watching it.
  Future<PreviewData> _shardAhead(RegionCode region, String shard) async {
    final subscription = ref.listenManual(
      previewShardOfProvider((region, shard)).future,
      (_, __) {},
    );
    try {
      return await subscription.read();
    } finally {
      subscription.close();
    }
  }

  /// The items only the regions ahead have, by id; none when they cannot be
  /// loaded, as the page is no worse for an item it shows by its id.
  Future<Map<String, ItemEntry>> _itemsAhead(RegionCode region) async {
    try {
      final preview = await _shardAhead(region, PreviewShard.items);
      return {
        for (final (_, item) in previewEntries(preview, (c) => c.items))
          item.itemId: item,
      };
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('items of the regions ahead load failed', error, stackTrace);
      return const {};
    }
  }

  /// The battle, or why there is none to show.
  Future<void> _loadDetail(
    int token,
    Future<StageDetail> Function() fetch,
  ) async {
    try {
      final detail = await fetch();
      if (mounted && token == _loadToken) {
        // The service hands out the same battle until the data changes.
        setState(() {
          _detail = detail;
          _missingLevel = false;
        });
      }
    } on MissingLevelFailure {
      if (mounted && token == _loadToken) {
        setState(() {
          _detail = null;
          _missingLevel = true;
        });
      }
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('stage level load failed', error, stackTrace);
      if (mounted && token == _loadToken) {
        setState(
          () => _levelError = failureText(ref.read(i18nProvider), error),
        );
      }
    }
  }

  /// The items and operators the rewards and the rules name. A level has no
  /// rewards, so it goes [withItems] false; the rewards of a stage of a region
  /// [ahead] may be items only that region has.
  Future<void> _loadLinks(
    int token, {
    bool withItems = true,
    bool ahead = false,
  }) async {
    final region = ref.read(regionProvider);
    try {
      final items = withItems
          ? await ref
              .read(itemServiceProvider)
              .listItems(ItemQuery(region: region))
          : const <ItemEntry>[];
      final operators = await ref
          .read(operatorServiceProvider)
          .listOperators(OperatorQuery(region: region));
      final itemsAhead = ahead && mounted
          ? await _itemsAhead(region)
          : const <String, ItemEntry>{};
      if (mounted && token == _loadToken) {
        setState(() {
          _items = {
            ...itemsAhead,
            for (final item in items) item.itemId: item,
          };
          _operatorNames = {
            for (final operator in operators) operator.id: operator.name,
          };
        });
      }
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('stage links load failed', error, stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final tools = ref.watch(nexusToolsProvider);
    bool available(NexusTool tool) =>
        tools.any((known) => known.id == tool.id && known.available);

    final _Header header;
    final Widget content;
    switch (widget.source) {
      case LevelSource(ref: final level):
        final code = _known(level.code);
        final title = _levelTitle(i18n, level);
        header = _Header(
          i18n: i18n,
          code: code,
          // Next to a code goes the level's name, if the host has one;
          // without a code the title stands alone.
          name: code == null ? title : _known(level.title),
          stage: null,
          zone: null,
          event: null,
          backTooltip: i18n.t('common.back'),
          variants: const [],
          onBack: widget.onBack,
          onVariant: null,
        );
        content = _body(
          i18n,
          code: title,
          stage: null,
          ahead:
              level.source == ref.watch(regionProvider) ? null : level.source,
          codex: available(enemiesTool),
        );
      case StageSource():
        final stage = _stage;
        final names = ref.watch(stageZoneNamesProvider);
        final ahead = switch (_aheadSource) {
          final source? when stage != null => StageAhead(
              source: source,
              event: upcomingEventOfZone(names.events, stage.zoneId),
            ),
          _ => null,
        };
        final own = stage != null && ahead == null;
        final event = own ? names.eventOf(stage) : null;
        final eventId = event?.id ?? ahead?.event?.id;
        // A main story episode has a record without having an [event].
        final hasRecord = own && names.hasRecord(stage);
        final record = own ? names.recordOf(stage) : null;
        final story = own && available(storiesTool) ? _storyPath(stage) : null;
        header = _Header(
          i18n: i18n,
          code: stage?.code,
          name: stage?.name ?? i18n.t('stages.title'),
          stage: stage,
          zone: stage == null
              ? null
              : ahead == null
                  ? names.headingOf(stage)
                  : aheadLabel(stage, names, ahead.event),
          event: event,
          ahead: ahead,
          hasRecord: hasRecord,
          record: record,
          onEvent: eventId == null || !available(eventsTool)
              ? null
              : () => context.push(eventPath(eventId)),
          // Without a map there is nothing to place units on, and the
          // simulator plays no story environment.
          onSimulate: !own ||
                  stage.levelId == null ||
                  _missingLevel ||
                  StageDifficulty.of(stage) == StageDifficulty.story ||
                  !available(simTool)
              ? null
              : () => context.push(simPath(stage.stageId)),
          onModules: !own ||
                  !available(modulesTool) ||
                  !_hasModuleMission(stage.stageId)
              ? null
              : () => context.push(modulesStagePath(stage.stageId)),
          onStory: story == null ? null : () => context.push(story),
          backTooltip: i18n.t('stages.backToList'),
          variants: stage == null ? const [] : stageVariants(stage, _stages),
          onBack: widget.onBack,
          onVariant: widget.onVariant,
        );
        if (_errorMessage.isNotEmpty) {
          content = RdStatePanel(
            kind: RdStateKind.error,
            layout: RdStateLayout.left,
            title: i18n.t('stages.loadFailed'),
            message: _errorMessage,
            action: RdButton(
              label: i18n.t('kit.retry'),
              variant: RdButtonVariant.tonal,
              onPressed: () {
                // The stage may be one of a region ahead, whose failure the
                // list below this page keeps.
                ref.invalidate(previewShardOfProvider);
                unawaited(_load());
              },
            ),
          );
        } else if (stage == null) {
          content = _isLoading
              ? const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              : ToolMissingView(
                  title: i18n.t('stages.missing'),
                  message: i18n.t('common.missing.message'),
                  label: i18n.t('stages.backToList'),
                  path: NexusSection.stages.path,
                );
        } else {
          content = _body(
            i18n,
            code: stage.code,
            stage: stage,
            hasRecord: hasRecord,
            record: record,
            ahead: ahead == null ? null : RegionCode.parse(ahead.source),
            codex: available(enemiesTool),
          );
        }
    }

    return Material(
      color: RdColors.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: ListView(
              padding: compact
                  ? const EdgeInsets.fromLTRB(16, 16, 16, 24)
                  : const EdgeInsets.fromLTRB(32, 24, 32, 32),
              children: [
                if (widget.lead case final lead?) ...[
                  lead,
                  SizedBox(height: compact ? 12 : 16),
                ],
                content,
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The first of the episodes that play at [stage] or at another
  /// difficulty of it: the archive files them under one of the two. The
  /// reader leads on to the others.
  String? _storyPath(StageSummary stage) {
    final stories = ref.watch(storiesDataProvider).valueOrNull;
    if (stories == null) {
      return null;
    }
    for (final id in {
      stage.stageId,
      for (final variant in stageVariants(stage, _stages)) variant.stageId,
    }) {
      if (stories.episodesAt(id).firstOrNull case (final set, final episode)) {
        return storyEpisodePath(set.id, episode.id);
      }
    }
    return null;
  }

  /// Whether a module of an operator the user wants to see is unlocked by
  /// clearing the stage.
  bool _hasModuleMission(String stageId) {
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return ref.watch(
      modulesDataProvider.select(
        (data) =>
            data.valueOrNull?.stage(stageId)?.missions.any(
                  (mission) =>
                      includeUnreleased || !mission.$1.operator.isUnreleased,
                ) ??
            false,
      ),
    );
  }

  /// The battle's cards. [stage] adds what the stage table knows (briefing,
  /// rewards); a level file alone has [code] and its own numbers. With
  /// [hasRecord] the stage's event has an open permanent record, and
  /// [record] is the stage as that has it. With [codex] an enemy opens in
  /// the enemy codex. [ahead] is the region a stage or level comes from that
  /// the reader's region does not have yet.
  Widget _body(
    NexusI18n i18n, {
    required String code,
    required StageSummary? stage,
    required bool codex,
    bool hasRecord = false,
    StageRecord? record,
    RegionCode? ahead,
  }) {
    final detail = _detail;
    final immunity = ref.watch(stageImmunityInfoProvider).valueOrNull ??
        const StageImmunityInfo();
    final storyOnly = stage != null && stage.levelId == null;
    // The names and texts of tiles and devices; empty until the region's
    // data is read, and the legend then simply has nothing to list.
    final reference = ref.watch(regionReferenceProvider).valueOrNull ??
        const RegionReference();
    // Only a level of a region ahead can have a device this one lacks.
    final devicesAhead = ahead != null &&
            detail != null &&
            detail.devices.any(
              (device) => !reference.traps.containsKey(device.characterKey),
            )
        ? ref.watch(previewDevicesProvider).valueOrNull
        : null;
    final Widget mapCard;
    if (detail != null) {
      mapCard = StageSection(
        title: i18n.t('stages.map'),
        child: StagePlayer(
          detail: detail,
          code: code,
          i18n: i18n,
          immunity: immunity,
          legend: stageLegend(detail, reference, ahead: devicesAhead),
        ),
      );
    } else if (_missingLevel || storyOnly) {
      mapCard = RdNotice(
        text: i18n.t(storyOnly ? 'stages.storyOnly' : 'stages.noLevel'),
      );
    } else if (_levelError.isNotEmpty) {
      mapCard = RdStatePanel(
        kind: RdStateKind.error,
        layout: RdStateLayout.left,
        title: i18n.t('stages.levelFailed'),
        message: _levelError,
        action: RdButton(
          label: i18n.t('stages.retry'),
          onPressed: () => unawaited(_load()),
        ),
      );
    } else {
      mapCard = const StageSection(
        title: '',
        child: SizedBox(
          height: 240,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    // Without a stage the card has only the level's numbers: nothing to
    // show until they are there.
    final info = stage == null && detail == null
        ? null
        : _InfoCard(
            i18n: i18n,
            description: stage?.description,
            detail: detail,
            // A story scene has no map.
            pictured: storyOnly ? null : stage,
            // The pictures of a region ahead come later than its stages.
            keepsPicture: ahead != null,
          );
    final sixStarRules = stage?.sixStarRules ?? const <String>[];
    final hasRules = detail != null &&
        (detail.rules.isNotEmpty || detail.baseOptions != null);
    final rules = !hasRules && sixStarRules.isEmpty
        ? null
        : _RulesCard(
            i18n: i18n,
            detail: detail,
            optional: sixStarRules,
            // A rule names the player's units by id: devices, operators.
            unitNames: {..._operatorNames, ...reference.traps},
          );
    final Widget? rewards;
    if (stage == null) {
      rewards = null;
    } else if (StageCategory.of(stage) == StageCategory.annihilation) {
      // It has no reward list: everything it gives is on its ladder.
      // The ladder is in the region's own data only.
      rewards = ahead == null
          ? StageAnnihilationCard(i18n: i18n, stageId: stage.stageId)
          : null;
    } else if ((record?.stage ?? stage).rewards.isEmpty) {
      rewards = null;
    } else {
      rewards = StageRewardsCard(
        i18n: i18n,
        stage: stage,
        items: _items,
        operatorNames: _operatorNames,
        hasRecord: hasRecord,
        record: record,
        aheadSource: ahead?.value,
      );
    }
    // The level's region may not be the one an enemy's text comes from.
    final preview =
        ahead == null ? null : ref.watch(previewEnemiesProvider).valueOrNull;
    final enemies = detail == null || detail.enemies.isEmpty
        ? null
        : _EnemiesCard(
            i18n: i18n,
            detail: detail,
            immunity: immunity,
            codex: codex,
            unreleasedSource: ahead == null
                ? null
                : (enemyId) => preview?.sourceOfEnemy(enemyId) ?? ahead.value,
            hasPage: (enemyId) => preview?.enemy(enemyId) != null,
          );
    final notice = stage == null || ahead == null
        ? null
        : RdNotice(
            text: i18n.t(
              'stages.ahead.page',
              {'source': ahead.value.toUpperCase()},
            ),
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1100) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (notice != null) ...[notice, const SizedBox(height: 16)],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 680, child: mapCard),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (info != null) info,
                        if (rules != null) ...[
                          const SizedBox(height: 16),
                          rules,
                        ],
                        if (rewards != null) ...[
                          const SizedBox(height: 16),
                          rewards,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (enemies != null) ...[const SizedBox(height: 16), enemies],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (notice != null) ...[notice, const SizedBox(height: 14)],
            mapCard,
            if (info != null) ...[const SizedBox(height: 14), info],
            if (rules != null) ...[const SizedBox(height: 14), rules],
            if (rewards != null) ...[const SizedBox(height: 14), rewards],
            if (enemies != null) ...[const SizedBox(height: 14), enemies],
          ],
        );
      },
    );
  }
}

/// Whether [a] and [b] show the same stage or the same level file.
bool _sameBattle(StageViewSource a, StageViewSource b) {
  return switch ((a, b)) {
    (StageSource(stageId: final x), StageSource(stageId: final y)) => x == y,
    (LevelSource(ref: final x), LevelSource(ref: final y)) =>
      x.key == y.key && x.difficulty == y.difficulty && x.source == y.source,
    _ => false,
  };
}

/// [text], or null when it says nothing: the mode tables leave the code and
/// the name of some levels empty.
String? _known(String? text) =>
    text == null || text.trim().isEmpty ? null : text;

/// What the header and the map label call a level: its code, else its
/// name, else the file name without `level_` (`main_01-07`).
String _levelTitle(NexusI18n i18n, LevelRef ref) {
  final known = _known(ref.code) ?? _known(ref.title);
  if (known != null) {
    return known;
  }
  final file = ref.levelId.split('/').last;
  final name =
      file.toLowerCase().startsWith('level_') ? file.substring(6) : file;
  return name.isEmpty ? i18n.t('levels.untitled') : name;
}

/// How many enemies of [detail] the game counts, and how many more appear.
(int counted, int uncounted) _enemyTotals(StageDetail detail) {
  var counted = 0;
  var uncounted = 0;
  for (final enemy in detail.enemies) {
    if (enemy.notCounted) {
      uncounted += enemy.count;
    } else {
      counted += enemy.count;
    }
  }
  return (counted, uncounted);
}

/// What a three-star clear gives for the stage table's [gain]: the game's
/// `completeGainBonus` (1.2 in the constants table of every region).
int _threeStarGain(int gain) => (gain * 1.2).round();

/// DP per second for the seconds one point takes; a rule that stops the
/// natural recovery writes a huge number of seconds.
String _costRecovery(NexusI18n i18n, double secondsPerPoint) {
  if (secondsPerPoint <= 0) {
    return '-';
  }
  if (secondsPerPoint >= 9999) {
    return i18n.t('stages.costRecovery.none');
  }
  return i18n.t('stages.perSecond', {
    'value': formatStageWhole(1 / secondsPerPoint),
  });
}

class _Header extends StatelessWidget {
  const _Header({
    required this.i18n,
    required this.code,
    required this.name,
    required this.stage,
    required this.zone,
    required this.event,
    required this.backTooltip,
    this.ahead,
    this.hasRecord = false,
    this.record,
    required this.variants,
    required this.onBack,
    required this.onVariant,
    this.onEvent,
    this.onSimulate,
    this.onModules,
    this.onStory,
  });

  final NexusI18n i18n;

  /// The short code before the name; a level may come without one.
  final String? code;

  /// Null only next to a [code].
  final String? name;

  /// Gives the chips and the selected variant; null for a level file and
  /// while the stage is not known.
  final StageSummary? stage;

  /// The zone [stage] is in, with its event.
  final String? zone;
  final StageEvent? event;

  /// Where [stage] is from when the region does not have it yet.
  final StageAhead? ahead;

  /// Whether the event of [stage] has an open permanent record.
  final bool hasRecord;

  /// [stage] as that record has it; null while the event itself runs.
  final StageRecord? record;

  /// Opens the page of [event], or of the one of [ahead]; null shows the zone
  /// as plain text.
  final VoidCallback? onEvent;

  /// Opens the stage in the placement simulator; null hides the button.
  final VoidCallback? onSimulate;

  /// Opens the module missions of the stage; null hides the button.
  final VoidCallback? onModules;

  /// Opens the story told at the stage; null hides the button.
  final VoidCallback? onStory;
  final String backTooltip;
  final List<StageSummary> variants;
  final VoidCallback onBack;

  /// Null hides the variant switch.
  final ValueChanged<String>? onVariant;

  /// The EXP or LMD of a clear. The data does not list what a record with a
  /// cost of its own gives, so that is marked as [estimated].
  Widget _gain(String text, {required bool estimated}) {
    if (!estimated) {
      return RdPill(label: text);
    }
    return Tooltip(
      message: i18n.t('stages.gainEstimateNote'),
      child: RdPill(label: i18n.t('stages.gainEstimate', {'gain': text})),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    final stage = this.stage;
    final code = this.code;
    final name = this.name;
    final onVariant = this.onVariant;
    final record = this.record;
    final gains = record?.stage ?? stage;
    final chips = stage == null || stage.levelId == null
        ? const <Widget>[]
        : [
            // The floors of the Stationary Security Service cost none; a
            // record that is free where the event was not says so.
            if (record != null && record.ownCost)
              RdPill(
                label: i18n.t('stages.apRecord', {'ap': record.stage.apCost}),
              )
            else if (stage.apCost > 0)
              RdPill(
                label: i18n.t(
                  // The permanent record may cost another amount.
                  hasRecord && !(record?.costKnown ?? false)
                      ? 'farm.row.apEvent'
                      : 'stages.ap',
                  {'ap': stage.apCost},
                ),
              ),
            // The table writes `-` or nothing for a stage without one.
            if (_known(stage.dangerLevel) case final level? when level != '-')
              RdPill(
                label: i18n.t('stages.recommended', {'level': level}),
              ),
            if (gains!.expGain > 0)
              _gain(
                i18n.t('stages.exp', {
                  'exp': formatWholeNumber(gains.expGain),
                  'full': formatWholeNumber(_threeStarGain(gains.expGain)),
                }),
                estimated: record?.ownCost ?? false,
              ),
            if (gains.goldGain > 0)
              _gain(
                i18n.t('stages.lmd', {
                  'lmd': formatWholeNumber(gains.goldGain),
                  'full': formatWholeNumber(_threeStarGain(gains.goldGain)),
                }),
                estimated: record?.ownCost ?? false,
              ),
          ];
    final variantSwitch =
        variants.length < 2 || stage == null || onVariant == null
            ? null
            : SizedBox(
                // Four variants still fit a phone's width.
                width: variants.length *
                    (compact ? (variants.length > 3 ? 80.0 : 84.0) : 88.0),
                child: RdSegmented<String>(
                  semanticLabel: i18n.t('stages.difficulty'),
                  height: compact ? 40 : 36,
                  segments: [
                    for (final variant in variants)
                      RdSegment(
                        variant.stageId,
                        i18n.t(StageDifficulty.of(variant)!.labelKey),
                      ),
                  ],
                  selected: stage.stageId,
                  onChanged: onVariant,
                ),
              );
    final zoneText = _zone(compact ? RdText.small : RdText.muted);
    final marks = [
      if (ahead case final ahead?) ...[
        UnreleasedBadge(label: unreleasedLabel(i18n, ahead.source)),
        Text(
          aheadEstimate(i18n, ahead),
          style: ahead.estimatedStartTime == null
              ? RdText.small
              : RdText.small.copyWith(color: RdColors.estimate),
        ),
      ],
    ];
    final permanent = event?.isPermanent ?? false
        ? Tooltip(
            message: i18n.t('stages.event.permanentNote'),
            child: RdPill(
              label: i18n.t('stages.event.permanent'),
              color: RdColors.successFill,
              textColor: RdColors.success,
            ),
          )
        : null;
    final simulate = onSimulate == null
        ? null
        : RdButton(
            label: i18n.t('sim.tool.title'),
            icon: simTool.icon,
            height: compact ? 40 : 36,
            variant: RdButtonVariant.tonal,
            onPressed: onSimulate,
          );
    final modules = onModules == null
        ? null
        : RdButton(
            key: const Key('stage-modules'),
            label: i18n.t('modules.tool.title'),
            icon: modulesTool.icon,
            height: compact ? 40 : 36,
            variant: RdButtonVariant.tonal,
            onPressed: onModules,
          );
    final story = onStory == null
        ? null
        : RdButton(
            key: const Key('stage-story'),
            label: i18n.t('stories.tool.title'),
            icon: storiesTool.icon,
            height: compact ? 40 : 36,
            variant: RdButtonVariant.tonal,
            onPressed: onStory,
          );
    Widget? codeText;
    if (code != null) {
      codeText = Text(
        code,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: RdText.mono(
          fontSize: compact ? 20 : 24,
          fontWeight: FontWeight.w700,
        ),
      );
      if (name == null) {
        // Alone, the code is the page's heading.
        codeText = Semantics(header: true, child: codeText);
      }
    }
    final title = Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        if (codeText != null) ...[
          // Codes like `MN-EX-1` are long: they shrink with the name rather
          // than push it out.
          Flexible(child: codeText),
          if (name != null) const SizedBox(width: 10),
        ],
        if (name != null)
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: compact ? RdText.mobileTitle : RdText.pageTitle,
              ),
            ),
          ),
      ],
    );

    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(4, 6, 16, 12)
          : const EdgeInsets.fromLTRB(24, 16, 32, 16),
      decoration: const BoxDecoration(
        color: RdColors.surface1,
        border: Border(bottom: BorderSide(color: RdColors.hairline)),
      ),
      child: SafeArea(
        bottom: false,
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      RdIconButton(
                        icon: Icons.chevron_left,
                        tooltip: backTooltip,
                        filled: false,
                        onPressed: onBack,
                      ),
                      const SizedBox(width: 4),
                      Expanded(child: title),
                    ],
                  ),
                  if (zoneText != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 2),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: zoneText,
                      ),
                    ),
                  if (chips.isNotEmpty ||
                      marks.isNotEmpty ||
                      permanent != null ||
                      variantSwitch != null ||
                      simulate != null ||
                      modules != null ||
                      story != null) ...[
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ...marks,
                          if (permanent != null) permanent,
                          ...chips,
                          if (variantSwitch != null) variantSwitch,
                          if (simulate != null) simulate,
                          if (modules != null) modules,
                          if (story != null) story,
                        ],
                      ),
                    ),
                  ],
                ],
              )
            : Row(
                children: [
                  RdIconButton(
                    icon: Icons.chevron_left,
                    tooltip: backTooltip,
                    onPressed: onBack,
                  ),
                  const SizedBox(width: 14),
                  // The chips go under the title, so a long code or name
                  // only shortens the title.
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        title,
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (zoneText != null)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: zoneText,
                              ),
                            ...marks,
                            if (permanent != null) permanent,
                            ...chips,
                          ],
                        ),
                      ],
                    ),
                  ),
                  // The title keeps more than half of a narrow window: the
                  // buttons go on two lines there.
                  if (simulate != null ||
                      modules != null ||
                      story != null ||
                      variantSwitch != null) ...[
                    const SizedBox(width: 16),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width *
                            (context.rdLayout == RdLayout.medium ? 0.42 : 0.6),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (simulate != null) simulate,
                          if (modules != null) modules,
                          if (story != null) story,
                          if (variantSwitch != null) variantSwitch,
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  /// The zone's name, a link to its event where that has a page.
  Widget? _zone(TextStyle style) {
    final zone = _known(this.zone);
    if (zone == null) {
      return null;
    }
    final onEvent = this.onEvent;
    final eventName = event?.name ?? ahead?.event?.name;
    if (onEvent == null || eventName == null) {
      return Text(zone, style: style);
    }
    return Semantics(
      button: true,
      label: i18n.t('stages.event.open', {'name': eventName}),
      onTap: onEvent,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.chip),
        onTap: onEvent,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(zone, style: style.copyWith(color: RdColors.link)),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.i18n,
    required this.description,
    required this.detail,
    required this.pictured,
    this.keepsPicture = false,
  });

  final NexusI18n i18n;

  /// The stage's briefing, with the game's markup.
  final String? description;
  final StageDetail? detail;

  /// The stage whose map picture is shown; null for none.
  final StageSummary? pictured;

  /// Whether a missing picture leaves its place, which says so.
  final bool keepsPicture;

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    final description = this.description;
    final pictured = this.pictured;
    final briefing = description == null || description.trim().isEmpty
        ? null
        : Text.rich(
            stageTextSpan(
              description,
              style: RdText.body.copyWith(height: 1.55),
            ),
          );
    final values = <_InfoValue>[];
    if (detail != null) {
      final options = detail.options;
      final base = detail.baseOptions;
      // [before] is the level's own number, shown when a rule changed it.
      void add(String key, String value, [String? before, String? note]) =>
          values.add(
            (
              key: key,
              value: value,
              base: before == null || before == value ? null : before,
              note: note,
            ),
          );
      add(
        'stages.characterLimit',
        '${options.characterLimit}',
        base == null ? null : '${base.characterLimit}',
      );
      add(
        'stages.lifePoint',
        '${options.maxLifePoint}',
        base == null ? null : '${base.maxLifePoint}',
      );
      final (counted, uncounted) = _enemyTotals(detail);
      add(
        'stages.enemyTotal',
        '$counted',
        null,
        uncounted == 0
            ? null
            : i18n.t('stages.notCounted.more', {'count': uncounted}),
      );
      add(
        'stages.initialCost',
        '${options.initialCost}',
        base == null ? null : '${base.initialCost}',
      );
      add(
        'stages.maxCost',
        '${options.maxCost}',
        base == null ? null : '${base.maxCost}',
      );
      add(
        'stages.costRecovery',
        _costRecovery(i18n, options.costIncreaseTime),
        base == null ? null : _costRecovery(i18n, base.costIncreaseTime),
      );
      add('stages.lastSpawn', formatStageTime(detail.lastSpawnTime));
      if (detail.initialDangerLevel case final level?) {
        // The briefings of a few floors name another number, and nothing
        // says which one is out of date: this one says where it is from.
        values.add(
          (
            key: 'stages.initialDanger',
            value: '$level',
            base: null,
            note: i18n.t('stages.fromLevelData'),
          ),
        );
      }
    }
    return StageSection(
      title: i18n.t('stages.info'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (values.isNotEmpty) ...[
            RdAutoGrid(
              columns: 3,
              gap: 8,
              equalHeight: true,
              children: [
                for (final entry in values)
                  RdInset(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i18n.t(entry.key), style: RdText.small),
                        const SizedBox(height: 2),
                        Text(
                          entry.value,
                          style: RdText.mono(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: entry.base == null
                                ? RdColors.text
                                : RdColors.warningText,
                          ),
                        ),
                        if (entry.base case final base?)
                          Text(
                            i18n.t('stages.changedFrom', {'value': base}),
                            style: const TextStyle(
                              fontSize: 11,
                              color: RdColors.muted,
                            ),
                          ),
                        if (entry.note case final note?)
                          Text(
                            note,
                            style: const TextStyle(
                              fontSize: 11,
                              color: RdColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          if (pictured == null)
            briefing ?? const SizedBox.shrink()
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final beside = constraints.maxWidth >= 480;
                final preview = StageMapPreview(
                  i18n: i18n,
                  previewId: mapPreviewId(pictured),
                  code: pictured.code,
                  keepsPlace: keepsPicture,
                  margin: briefing == null
                      ? EdgeInsets.zero
                      : beside
                          ? const EdgeInsets.only(right: 16)
                          : const EdgeInsets.only(top: 14),
                );
                if (!beside) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [if (briefing != null) briefing, preview],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 240),
                      child: preview,
                    ),
                    if (briefing != null) Expanded(child: briefing),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

/// One number of the info card; [base] is the level's own value when a rule
/// of the difficulty changed it, [note] says where the value is from.
typedef _InfoValue = ({String key, String value, String? base, String? note});

/// The stat names of the enemy columns, by `EnemyStats` field.
const _statLabels = {
  'maxHp': 'stages.col.hp',
  'atk': 'stages.col.atk',
  'def': 'stages.col.def',
  'magicResistance': 'stages.col.res',
  'moveSpeed': 'stages.col.speed',
  'attackSpeed': 'stages.col.attackSpeed',
  'massLevel': 'stages.col.weight',
  'rangeRadius': 'stages.col.range',
};

/// The same names for the attributes of the player's units, by the name a
/// rule gives them (`StageRuneApplier.allyAttributeNames`).
const _allyStatLabels = {
  'max_hp': 'stages.col.hp',
  'atk': 'stages.col.atk',
  'def': 'stages.col.def',
  'magic_resistance': 'stages.col.res',
  'attack_speed': 'stages.col.attackSpeed',
};

/// The enemy stats the table and the cards have a column for: a change of
/// one shows there, a change of another only in the row's pill.
const _shownStats = {
  'maxHp',
  'atk',
  'def',
  'magicResistance',
  'blockCnt',
  'moveSpeed',
  'rangeRadius',
};

/// The rules of the stage's difficulty: what they change, the rules the
/// page does not interpret as the level writes them, and for a six-star
/// stage the conditions the player picks from.
class _RulesCard extends StatefulWidget {
  const _RulesCard({
    required this.i18n,
    required this.detail,
    required this.optional,
    this.unitNames = const {},
  });

  final NexusI18n i18n;

  /// Null while the level is not read: only [optional] shows then.
  final StageDetail? detail;

  /// The texts of a six-star stage's selectable conditions.
  final List<String> optional;

  /// The names of the devices and operators a rule may list, by id.
  final Map<String, String> unitNames;

  @override
  State<_RulesCard> createState() => _RulesCardState();
}

class _RulesCardState extends State<_RulesCard> {
  bool _rawOpen = false;

  NexusI18n get i18n => widget.i18n;

  /// Whether [rule] is for enemies of which the stage has none. Then it
  /// changes nothing here and stays with the rules listed as written.
  static bool _missesStage(StageRule rule, StageDetail detail) {
    if (rule.kind != StageRuleKind.enemyAttributes &&
        rule.kind != StageRuleKind.enemyAttributeAdds) {
      return false;
    }
    final only = rule.ids('enemy');
    return only.isNotEmpty &&
        !detail.enemies.any((enemy) => only.contains(enemy.enemyId));
  }

  /// The lines of the rules the numbers and the enemies already include.
  List<String> _applied(StageDetail detail) {
    final lines = <String>[];
    final options = detail.options;
    final base = detail.baseOptions;
    if (base != null) {
      void change(String key, String before, String after) {
        if (before != after) {
          lines.add('${i18n.t(key)}: $before → $after');
        }
      }

      change(
        'stages.characterLimit',
        '${base.characterLimit}',
        '${options.characterLimit}',
      );
      change(
        'stages.lifePoint',
        '${base.maxLifePoint}',
        '${options.maxLifePoint}',
      );
      change(
        'stages.initialCost',
        '${base.initialCost}',
        '${options.initialCost}',
      );
      change('stages.maxCost', '${base.maxCost}', '${options.maxCost}');
      change(
        'stages.costRecovery',
        _costRecovery(i18n, base.costIncreaseTime),
        _costRecovery(i18n, options.costIncreaseTime),
      );
    }
    final names = {
      for (final enemy in detail.enemies) enemy.enemyId: enemy.name,
    };
    String named(Iterable<String> ids) =>
        ids.map((id) => names[id] ?? id).join(', ');
    for (final rule in detail.rules) {
      if (_missesStage(rule, detail)) {
        continue;
      }
      switch (rule.kind) {
        case StageRuleKind.enemyAttributes || StageRuleKind.enemyAttributeAdds:
          final adds = rule.kind == StageRuleKind.enemyAttributeAdds;
          final changes = [
            for (final value in rule.values)
              if (StageRuneApplier.enemyField(rule.key, value.key)
                  case final field?)
                if (value.value case final change?
                    when change != (adds ? 0 : 1))
                  '${i18n.t(_statLabels[field]!)} '
                      '${adds ? (change > 0 ? '+' : '') : '×'}'
                      '${formatStageWhole(change)}',
          ];
          if (changes.isEmpty) {
            continue;
          }
          // Six-star stages share one rule that lists every enemy of their
          // episode: only the ones this stage has are named.
          final only = rule.ids('enemy').where(names.containsKey);
          final except = rule.ids('enemy_exclude').where(names.containsKey);
          var who = only.isEmpty || only.toSet().containsAll(names.keys)
              ? i18n.t('stages.rule.allEnemies')
              : named(only);
          if (except.isNotEmpty) {
            who += ' (${i18n.t('stages.rule.except', {
                  'names': named(except),
                })})';
          }
          lines.add('$who: ${changes.join(' · ')}');
        case StageRuleKind.enemyReplace:
          lines.add(
            i18n.t('stages.rule.replace', {
              'from': named(rule.ids('key')),
              'to': named(rule.ids('value')),
            }),
          );
        case StageRuleKind.allyAttributes:
          final changes = [
            for (final value in rule.values)
              if (_allyStatLabels[value.key] case final label?)
                if (value.value case final factor? when factor != 1)
                  '${i18n.t(label)} ×${formatStageWhole(factor)}',
          ];
          if (changes.isEmpty) {
            continue;
          }
          final units = rule.ids('char');
          final who = units.isEmpty
              ? i18n.t('stages.rule.allAllies')
              : units.map((id) => widget.unitNames[id] ?? id).join(', ');
          lines.add('$who: ${changes.join(' · ')}');
        case StageRuleKind.lifePoint ||
              StageRuleKind.costRecovery ||
              StageRuleKind.initialCost ||
              StageRuleKind.deployLimit ||
              StageRuleKind.maxCost ||
              StageRuleKind.other:
          // The numbers above say the first five; the last are listed raw.
          break;
      }
    }
    return lines;
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final applied = detail == null ? const <String>[] : _applied(detail);
    final raw = [
      if (detail != null)
        for (final rule in detail.rules)
          if (rule.kind == StageRuleKind.other || _missesStage(rule, detail))
            rule,
    ];
    final assumed = [
      if (detail != null)
        for (final enemy in detail.enemies)
          if (enemy.assumedStats.isNotEmpty)
            '${enemy.name} (${[
              for (final field in enemy.assumedStats)
                i18n.t(_statLabels[field]!),
            ].join(', ')})',
    ];
    const line = TextStyle(fontSize: 13, height: 1.5, color: RdColors.text);
    Widget bullet(Widget child) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('· ', style: line),
              Expanded(child: child),
            ],
          ),
        );
    return StageSection(
      title: i18n.t('stages.rules'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (applied.isNotEmpty) ...[
            for (final text in applied) bullet(Text(text, style: line)),
            const SizedBox(height: 2),
            Text(i18n.t('stages.rules.note'), style: RdText.caption),
            if (assumed.isNotEmpty)
              Text(
                i18n.t('stages.rules.assumed', {'names': assumed.join(', ')}),
                style: RdText.caption,
              ),
          ],
          if (widget.optional.isNotEmpty) ...[
            if (applied.isNotEmpty) const SizedBox(height: 14),
            Text(i18n.t('stages.rules.optional'), style: RdText.small),
            const SizedBox(height: 6),
            for (final text in widget.optional)
              bullet(Text.rich(stageTextSpan(text, style: line))),
            const SizedBox(height: 2),
            Text(i18n.t('stages.rules.optionalNote'), style: RdText.caption),
          ],
          if (raw.isNotEmpty) ...[
            if (applied.isNotEmpty || widget.optional.isNotEmpty)
              const SizedBox(height: 10),
            Semantics(
              button: true,
              expanded: _rawOpen,
              child: InkWell(
                borderRadius: BorderRadius.circular(RdRadii.control),
                onTap: () => setState(() => _rawOpen = !_rawOpen),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          i18n.t('stages.rule.raw', {'count': raw.length}),
                          style: RdText.secondary.copyWith(fontSize: 13),
                        ),
                      ),
                      Icon(
                        _rawOpen ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                        color: RdColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_rawOpen) ...[
              Text(i18n.t('stages.rule.rawNote'), style: RdText.caption),
              const SizedBox(height: 8),
              for (final rule in raw)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: RdInset(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rule.key,
                          style: RdText.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (rule.values.isNotEmpty)
                          Text(
                            [
                              for (final value in rule.values)
                                '${value.key} = ${_rawValue(value)}',
                            ].join('\n'),
                            style: RdText.mono(
                              fontSize: 12,
                              color: RdColors.secondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

/// A rule's value as the level writes it: its text, else its number.
String _rawValue(EnemyValue value) {
  final text = value.text;
  if (text != null && text.isNotEmpty) {
    return text;
  }
  final number = value.value;
  return number == null ? '-' : formatStageWhole(number);
}

/// The stage's enemies: a table (PC) or cards (phones), and the details of
/// the chosen one (archive text, abilities, the stats the table leaves out).
///
/// A number the stage changes is marked in the rows: an arrow for a rule of
/// the difficulty, an asterisk for a value the stage itself sets.
class _EnemiesCard extends StatefulWidget {
  const _EnemiesCard({
    required this.i18n,
    required this.detail,
    required this.immunity,
    required this.codex,
    this.unreleasedSource,
    this.hasPage,
  });

  final NexusI18n i18n;
  final StageDetail detail;
  final StageImmunityInfo immunity;

  /// Whether the enemy codex is there to open an enemy in.
  final bool codex;

  /// In a level the reader's region does not have yet: the region code an
  /// enemy that region lacks has its name and texts from.
  final String Function(String enemyId)? unreleasedSource;

  /// Whether the codex has a page for an enemy the region lacks; null when it
  /// has none for any.
  final bool Function(String enemyId)? hasPage;

  @override
  State<_EnemiesCard> createState() => _EnemiesCardState();
}

class _EnemiesCardState extends State<_EnemiesCard> {
  /// The enemy whose details show; on phones an empty id folds them all.
  String? _selected;

  NexusI18n get i18n => widget.i18n;

  List<StageEnemy> get _enemies =>
      [...widget.detail.enemies]..sort((a, b) => b.count.compareTo(a.count));

  String _range(EnemyStats stats) => stats.rangeRadius <= 0
      ? i18n.t('stages.melee')
      : formatStageDecimal(stats.rangeRadius);

  /// Whether the codex has a page for [enemy]: one only the level defines
  /// is not in the data of any region.
  bool _linked(StageEnemy enemy) =>
      widget.codex &&
      (enemy.inRegionData || (widget.hasPage?.call(enemy.enemyId) ?? false));

  void _openCodex(StageEnemy enemy) => context.push(enemyPath(enemy.enemyId));

  /// Whether [enemy] gets the pill that says its stats are this stage's:
  /// when the stage itself sets one, or a rule changes one the row has no
  /// column for. A rule on a shown stat is marked at the number, and one
  /// pill per row would say the same on every row of a Challenge Mode.
  bool _changed(StageEnemy enemy) =>
      enemy.overridden.isNotEmpty ||
      enemy.ruleBase.keys.any((field) => !_shownStats.contains(field));

  /// The pills after an enemy's name: that the region does not have it yet,
  /// the level it comes at when that is not its first, that the game does
  /// not count it, and that its stats are this stage's.
  List<Widget> _marks(StageEnemy enemy) => [
        if (widget.unreleasedSource case final sourceOf?
            when !enemy.inRegionData)
          UnreleasedBadge(
            label: unreleasedLabel(i18n, sourceOf(enemy.enemyId)),
          ),
        if (enemy.level > 0)
          RdPill(
            label: i18n.t('stages.enemyLevel', {'level': enemy.level}),
            color: RdColors.accentSoft,
            textColor: RdColors.accentText,
          ),
        if (enemy.notCounted)
          RdPill(label: i18n.t('stages.notCounted'), color: RdColors.white10),
        if (_changed(enemy))
          RdPill(
            label: i18n.t('stages.statsChanged'),
            color: RdColors.warningFill,
            textColor: RdColors.warningText,
          ),
      ];

  /// A stat of [enemy] ([field] of `EnemyStats`, now [value]) with its
  /// marks.
  Widget _stat(
    StageEnemy enemy,
    String field,
    num value,
    String text, {
    required double fontSize,
  }) {
    final before = enemy.ruleBase[field];
    final own = enemy.overridden.contains(field);
    final color = before != null
        ? RdColors.warningText
        : own
            ? RdColors.accentText
            : RdColors.text;
    // A long number with both marks is wider than a narrow column: it
    // shrinks rather than wrap.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: RdText.mono(fontSize: fontSize, color: color)),
          if (before != null)
            Icon(
              value < before ? Icons.arrow_drop_down : Icons.arrow_drop_up,
              size: 16,
              color: RdColors.warningText,
              semanticLabel: i18n.t('stages.changed.rule'),
            ),
          if (own)
            Text(
              '*',
              semanticsLabel: i18n.t('stages.changed.stage'),
              style:
                  RdText.mono(fontSize: fontSize, color: RdColors.accentText),
            ),
        ],
      ),
    );
  }

  /// What the marks mean; null when no row has one.
  Widget? _markLegend(List<StageEnemy> enemies) {
    // A changed stat without a column has the pill, not a mark.
    final rule =
        enemies.any((enemy) => enemy.ruleBase.keys.any(_shownStats.contains));
    final own =
        enemies.any((enemy) => enemy.overridden.any(_shownStats.contains));
    if (!rule && !own) {
      return null;
    }
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (rule)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.arrow_drop_up,
                size: 16,
                color: RdColors.warningText,
              ),
              Flexible(
                child: Text(
                  i18n.t('stages.changed.rule'),
                  style: RdText.caption,
                ),
              ),
            ],
          ),
        if (own)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '* ',
                style: RdText.mono(fontSize: 12, color: RdColors.accentText),
              ),
              Flexible(
                child: Text(
                  i18n.t('stages.changed.stage'),
                  style: RdText.caption,
                ),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final enemies = _enemies;
    final (counted, uncounted) = _enemyTotals(widget.detail);
    final compact = context.rdLayout == RdLayout.compact;
    final selectedId = _selected ?? enemies.first.enemyId;
    final selected = enemies.firstWhere(
      (enemy) => enemy.enemyId == selectedId,
      orElse: () => enemies.first,
    );
    final markLegend = _markLegend(enemies);
    final uncountedNote = uncounted == 0
        ? null
        : Text(
            i18n.t('stages.notCounted.note', {'count': uncounted}),
            style: RdText.caption,
          );
    return StageSection(
      title: i18n.t('stages.enemies'),
      trailing: Text(
        i18n.t('stages.enemiesSummary', {
          'kinds': enemies.length,
          'count': counted,
        }),
        style: RdText.small,
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _cards(enemies),
                if (uncountedNote != null) uncountedNote,
                if (markLegend != null) ...[
                  if (uncountedNote != null) const SizedBox(height: 4),
                  markLegend,
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _table(enemies, selected),
                const SizedBox(height: 8),
                Text(i18n.t('stages.enemyHint'), style: RdText.caption),
                if (uncountedNote != null) ...[
                  const SizedBox(height: 4),
                  uncountedNote,
                ],
                if (markLegend != null) ...[
                  const SizedBox(height: 4),
                  markLegend,
                ],
                const SizedBox(height: 12),
                StageEnemyDetails(
                  i18n: i18n,
                  enemy: selected,
                  immunity: widget.immunity,
                ),
              ],
            ),
    );
  }

  void _select(StageEnemy enemy) => setState(() => _selected = enemy.enemyId);

  Widget _table(List<StageEnemy> enemies, StageEnemy selected) {
    const numeric = TextAlign.right;
    final mono = RdText.mono(fontSize: 13);
    Widget head(String key, {TextAlign align = TextAlign.left}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Text(i18n.t(key), textAlign: align, style: RdText.small),
        );
    Widget cell(StageEnemy enemy, Widget child) => TableRowInkWell(
          onTap: () => _select(enemy),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: child,
          ),
        );
    Widget number(StageEnemy enemy, String text) =>
        cell(enemy, Text(text, textAlign: numeric, style: mono));
    Widget stat(StageEnemy enemy, String field, num value, String text) => cell(
          enemy,
          Align(
            alignment: Alignment.centerRight,
            child: _stat(enemy, field, value, text, fontSize: 13),
          ),
        );
    // As wide as the card, and scrolling where that is too narrow for the
    // eleven columns.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: math.max(960, constraints.maxWidth),
            maxWidth: math.max(960, constraints.maxWidth),
          ),
          child: Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            columnWidths: const {1: FlexColumnWidth(2.6)},
            children: [
              TableRow(
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: RdColors.border)),
                ),
                children: [
                  head('stages.col.index'),
                  head('stages.col.enemy'),
                  head('stages.col.level'),
                  head('stages.col.count', align: numeric),
                  head('stages.col.hp', align: numeric),
                  head('stages.col.atk', align: numeric),
                  head('stages.col.def', align: numeric),
                  head('stages.col.res', align: numeric),
                  head('stages.col.block', align: numeric),
                  head('stages.col.speed', align: numeric),
                  head('stages.col.range', align: numeric),
                ],
              ),
              for (final enemy in enemies)
                TableRow(
                  decoration: BoxDecoration(
                    color: enemy.enemyId == selected.enemyId
                        ? RdColors.accentSoft
                        : null,
                    border: const Border(
                      bottom: BorderSide(color: RdColors.hairline),
                    ),
                  ),
                  children: [
                    cell(
                      enemy,
                      Align(
                        alignment: Alignment.centerLeft,
                        child: RdPill(label: enemy.enemyIndex ?? '-'),
                      ),
                    ),
                    cell(
                      enemy,
                      Row(
                        children: [
                          StageEnemyIcon(enemy: enemy, size: 32),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (_linked(enemy))
                                  // A node of its own: the row around it
                                  // is a button too, and would take the
                                  // link's label for its own.
                                  Semantics(
                                    container: true,
                                    link: true,
                                    label: i18n.t('stages.openCodex', {
                                      'name': enemy.name,
                                    }),
                                    onTap: () => _openCodex(enemy),
                                    excludeSemantics: true,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(4),
                                      onTap: () => _openCodex(enemy),
                                      child: Text(
                                        enemy.name,
                                        style: RdText.body
                                            .copyWith(color: RdColors.link),
                                      ),
                                    ),
                                  )
                                else
                                  Text(enemy.name, style: RdText.body),
                                ..._marks(enemy),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    cell(
                      enemy,
                      Align(
                        alignment: Alignment.centerLeft,
                        child: StageLevelPill(
                          i18n: i18n,
                          levelType: enemy.levelType,
                        ),
                      ),
                    ),
                    number(enemy, '${enemy.count}'),
                    stat(
                      enemy,
                      'maxHp',
                      enemy.stats.maxHp,
                      formatWholeNumber(enemy.stats.maxHp),
                    ),
                    stat(
                      enemy,
                      'atk',
                      enemy.stats.atk,
                      formatWholeNumber(enemy.stats.atk),
                    ),
                    stat(
                      enemy,
                      'def',
                      enemy.stats.def,
                      formatWholeNumber(enemy.stats.def),
                    ),
                    stat(
                      enemy,
                      'magicResistance',
                      enemy.stats.magicResistance,
                      formatStageWhole(enemy.stats.magicResistance),
                    ),
                    stat(
                      enemy,
                      'blockCnt',
                      enemy.stats.blockCnt,
                      '${enemy.stats.blockCnt}',
                    ),
                    stat(
                      enemy,
                      'moveSpeed',
                      enemy.stats.moveSpeed,
                      formatStageDecimal(enemy.stats.moveSpeed),
                    ),
                    stat(
                      enemy,
                      'rangeRadius',
                      enemy.stats.rangeRadius,
                      _range(enemy.stats),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cards(List<StageEnemy> enemies) {
    Widget stat(
      StageEnemy enemy,
      String key,
      String field,
      num value,
      String text,
    ) =>
        Row(
          children: [
            // Two words stay on one line; what is longer wraps.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.textScalerOf(context).scale(62),
              ),
              child: Text(i18n.t(key), style: RdText.small),
            ),
            const SizedBox(width: 4),
            // The number takes what the label leaves, and shrinks there.
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: _stat(enemy, field, value, text, fontSize: 12),
              ),
            ),
          ],
        );
    final open = _selected ?? '';
    return Column(
      children: [
        for (final enemy in enemies)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: RdColors.surface3,
              borderRadius: BorderRadius.circular(RdRadii.inner),
              child: InkWell(
                borderRadius: BorderRadius.circular(RdRadii.inner),
                onTap: () => setState(
                  () => _selected = open == enemy.enemyId ? '' : enemy.enemyId,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          StageEnemyIcon(enemy: enemy, size: 36),
                          const SizedBox(width: 10),
                          if (enemy.enemyIndex != null) ...[
                            RdPill(label: enemy.enemyIndex!),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              enemy.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: RdColors.text,
                              ),
                            ),
                          ),
                          if (enemy.levelType != 'NORMAL') ...[
                            StageLevelPill(
                              i18n: i18n,
                              levelType: enemy.levelType,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            '×${enemy.count}',
                            style: RdText.mono(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      RdAutoGrid(
                        // Large text needs the width of two.
                        columns: MediaQuery.textScalerOf(context).scale(10) > 13
                            ? 2
                            : 3,
                        gap: 10,
                        children: [
                          stat(
                            enemy,
                            'stages.col.hp',
                            'maxHp',
                            enemy.stats.maxHp,
                            formatWholeNumber(enemy.stats.maxHp),
                          ),
                          stat(
                            enemy,
                            'stages.col.atk',
                            'atk',
                            enemy.stats.atk,
                            formatWholeNumber(enemy.stats.atk),
                          ),
                          stat(
                            enemy,
                            'stages.col.def',
                            'def',
                            enemy.stats.def,
                            formatWholeNumber(enemy.stats.def),
                          ),
                          stat(
                            enemy,
                            'stages.col.res',
                            'magicResistance',
                            enemy.stats.magicResistance,
                            formatStageWhole(enemy.stats.magicResistance),
                          ),
                          stat(
                            enemy,
                            'stages.col.speed',
                            'moveSpeed',
                            enemy.stats.moveSpeed,
                            formatStageDecimal(enemy.stats.moveSpeed),
                          ),
                          stat(
                            enemy,
                            'stages.col.range',
                            'rangeRadius',
                            enemy.stats.rangeRadius,
                            _range(enemy.stats),
                          ),
                        ],
                      ),
                      if (_marks(enemy) case final marks
                          when marks.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 4, children: marks),
                      ],
                      if (open == enemy.enemyId) ...[
                        if (_linked(enemy)) ...[
                          const SizedBox(height: 10),
                          RdButton(
                            label: i18n.t('stages.codex'),
                            icon: Icons.menu_book_outlined,
                            height: 40,
                            expand: true,
                            onPressed: () => _openCodex(enemy),
                          ),
                        ],
                        const SizedBox(height: 12),
                        StageEnemyDetails(
                          i18n: i18n,
                          enemy: enemy,
                          immunity: widget.immunity,
                          inset: false,
                          // The button above already opens the page.
                          codexLink: !_linked(enemy),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
