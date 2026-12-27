import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/events.dart';
import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_planner_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_providers.dart';
import '../gacha/gacha_providers.dart';
import '../gacha/gacha_tool.dart';
import '../shared/app_prefs.dart';
import '../shared/operator_obtain.dart';
import '../tools/tool_registry.dart';
import 'gacha_planner_controller.dart';
import 'gacha_planner_custom_sheet.dart';
import 'gacha_planner_help_sheet.dart';
import 'gacha_planner_row.dart';
import 'gacha_planner_settings.dart';
import 'gacha_planner_tool.dart';
import 'gacha_planner_widgets.dart';

/// Which banners the schedule shows.
enum GachaPlannerFilter { all, planned, limited }

/// The headhunting planner: what the player has and earns on one side, the
/// banners to come on the other. With [poolId] (a link) that banner is open
/// and in view.
class GachaPlannerScreen extends ConsumerStatefulWidget {
  const GachaPlannerScreen({
    this.poolId,
    super.key,
  });

  static const routeName = 'gacha-planner';

  /// The banner a link named; null without one.
  final String? poolId;

  @override
  ConsumerState<GachaPlannerScreen> createState() => _GachaPlannerScreenState();
}

class _GachaPlannerScreenState extends ConsumerState<GachaPlannerScreen> {
  late final GachaPlannerController _controller =
      ref.read(gachaPlannerProvider.notifier);

  final _open = <String>{};
  GachaPlannerFilter _filter = GachaPlannerFilter.all;

  /// Null until the user opened or closed it: open where there is room.
  bool? _incomeOpen;

  /// The link this page already followed, for the region it did so in, and
  /// whether it named no banner of the schedule.
  (RegionCode, String)? _followed;
  bool _unknownPool = false;

  /// Around the banner of the link.
  final _linkedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Read while `ref` can be used: the plan is written on dispose.
    _controller;
  }

  @override
  void dispose() {
    _controller.flush();
    super.dispose();
  }

  void _follow(GachaLedger ledger, RegionCode region) {
    final link = widget.poolId?.trim() ?? '';
    if (link.isEmpty || _followed == (region, link)) {
      return;
    }
    _followed = (region, link);
    _unknownPool = !ledger.rows.any((row) => row.id == link);
    if (_unknownPool) {
      return;
    }
    _open.add(link);
    _filter = GachaPlannerFilter.all;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _linkedKey.currentContext;
      if (target != null && target.mounted) {
        Scrollable.ensureVisible(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final region = ref.watch(regionProvider);
    final viewAsync = ref.watch(gachaViewProvider);
    final eventsAsync = ref.watch(eventsDataProvider);
    final account = ref.watch(accountProfileProvider);
    final planner = ref.watch(gachaPlannerProvider);
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final view = viewAsync.valueOrNull;

    final Widget body;
    if (viewAsync.hasError && !viewAsync.isLoading) {
      body = _Scroll(
        child: ToolFailureView(
          i18n: i18n,
          error: viewAsync.error!,
          onRetry: () => ref.invalidate(gachaDataOfProvider),
        ),
      );
    } else if (view == null ||
        !planner.loaded ||
        // Without them the numbers would jump a moment later.
        (eventsAsync.isLoading && !eventsAsync.hasValue) ||
        (account.isLoading && !account.hasValue)) {
      body = _Scroll(child: RdToolLoading(i18n: i18n));
    } else {
      final now = ref.watch(gachaClockProvider)();
      final today = gachaDayOf(now.toLocal());
      final plan = planner.of(region);
      final profile = account.valueOrNull;
      final events = eventsAsync.valueOrNull;
      final ledger = gachaLedger(
        data: view.data,
        plan: plan,
        holdings: gachaEffectiveHoldings(
          plan,
          region: region,
          account: profile,
          today: today,
        ),
        now: now,
        events: events,
        includeUnreleased: includeUnreleased,
      );
      _follow(ledger, region);
      body = _body(
        i18n: i18n,
        view: view,
        events: events,
        plan: plan,
        ledger: ledger,
        account: gachaAccountHoldings(profile, region),
        today: today,
        onEdit: (edit) => _controller.change(region, edit),
      );
    }

    return RdToolPage(
      title: i18n.t(gachaPlannerTool.titleKey),
      subtitle: i18n.t(gachaPlannerTool.summaryKey),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [
        if (view != null)
          RdIconButton(
            key: const Key('gp-help'),
            icon: Icons.help_outline,
            tooltip: i18n.t('gacha_planner.help.title'),
            onPressed: () => showGachaPlannerHelpSheet(
              context,
              view.data.income ?? gachaFallbackIncome,
            ),
          ),
      ],
      child: body,
    );
  }

  Widget _body({
    required NexusI18n i18n,
    required GachaView view,
    required EventsData? events,
    required GachaPlan plan,
    required GachaLedger ledger,
    required GachaHoldings? account,
    required int today,
    required GachaPlanEdit onEdit,
  }) {
    final wide = context.rdLayout == RdLayout.expanded;
    final holdings = GachaHoldingsCard(
      plan: plan,
      holdings: ledger.holdings,
      account: account,
      costs: ledger.costs,
      today: today,
      i18n: i18n,
      onEdit: onEdit,
    );
    final incomeOpen = _incomeOpen ?? wide;
    final income = GachaIncomeCard(
      settings: plan.income,
      table: view.data.income,
      open: incomeOpen,
      onToggle: () => setState(() => _incomeOpen = !incomeOpen),
      i18n: i18n,
      onEdit: onEdit,
    );
    final schedule = [
      if (_unknownPool)
        RdNotice(
          text: i18n.t('gacha_planner.unknown'),
          tone: RdNoticeTone.warn,
        ),
      if (events == null)
        RdNotice(
          text: i18n.t('gacha_planner.events.missing'),
          tone: RdNoticeTone.warn,
        ),
      if (ledger.gone.isNotEmpty)
        _Gone(
          names: [
            for (final id in ledger.gone) view.data.pool(id)?.name ?? id,
          ],
          i18n: i18n,
          onClear: () => onEdit((plan) => plan.without(ledger.gone)),
        ),
      GachaSummaryCard(ledger: ledger, i18n: i18n),
      ..._schedule(
        i18n: i18n,
        view: view,
        plan: plan,
        ledger: ledger,
        today: today,
        onEdit: onEdit,
      ),
    ];

    if (!wide) {
      return _Scroll(
        child: _Stack(children: [holdings, income, ...schedule]),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 420,
          child: _Scroll(child: _Stack(children: [holdings, income])),
        ),
        const SizedBox(width: 20),
        Expanded(child: _Scroll(child: _Stack(children: schedule))),
      ],
    );
  }

  List<Widget> _schedule({
    required NexusI18n i18n,
    required GachaView view,
    required GachaPlan plan,
    required GachaLedger ledger,
    required int today,
    required GachaPlanEdit onEdit,
  }) {
    final canSimulate = ref
        .watch(nexusToolsProvider)
        .any((tool) => tool.id == gachaTool.id && tool.available);
    final shown = [
      for (final row in ledger.rows)
        if (switch (_filter) {
          GachaPlannerFilter.all => true,
          GachaPlannerFilter.planned => row.isPlanned,
          GachaPlannerFilter.limited =>
            row.pool.kind == GachaBannerKind.limited ||
                row.pool.kind == GachaBannerKind.collaboration,
        })
          row,
    ];

    Future<void> editCustom(GachaCustomBanner? banner) async {
      final saved = await showGachaCustomSheet(
        context,
        id: banner?.id ?? plan.nextCustomId(),
        today: today,
        banner: banner,
      );
      if (saved != null && mounted) {
        onEdit((plan) => plan.withCustom(saved));
      }
    }

    final children = <Widget>[
      RdSegmented<GachaPlannerFilter>(
        key: const Key('gp-filter'),
        semanticLabel: i18n.t('gacha_planner.filter'),
        segments: [
          for (final filter in GachaPlannerFilter.values)
            RdSegment(
              filter,
              i18n.t('gacha_planner.filter.${filter.name}'),
              key: Key('gp-filter-${filter.name}'),
            ),
        ],
        selected: _filter,
        onChanged: (filter) => setState(() => _filter = filter),
      ),
    ];
    String? month;
    for (final row in shown) {
      final label = gachaPlannerMonth(i18n, row.row.day);
      if (label != month) {
        month = label;
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: RdHeading(label, fontSize: 14, color: RdColors.text2),
          ),
        );
      }
      children.add(
        KeyedSubtree(
          key: row.id == _followed?.$2 ? _linkedKey : ValueKey('row-${row.id}'),
          child: GachaPlanRowCard(
            view: view,
            plan: plan,
            entry: row,
            first: identical(row, ledger.rows.first),
            open: _open.contains(row.id),
            canSimulate: canSimulate,
            i18n: i18n,
            onToggle: () => setState(
              () => _open.remove(row.id) || _open.add(row.id),
            ),
            onEdit: onEdit,
            onEditCustom: () => editCustom(
              plan.custom.where((banner) => banner.id == row.id).firstOrNull,
            ),
          ),
        ),
      );
    }
    if (shown.isEmpty) {
      children.add(
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('gacha_planner.schedule.empty'),
        ),
      );
    }
    children.add(
      RdButton(
        key: const Key('gp-custom-add'),
        label: i18n.t('gacha_planner.custom.add'),
        icon: Icons.add,
        expand: true,
        onPressed: plan.custom.length >= gachaPlanMaxCustom
            ? null
            : () => editCustom(null),
      ),
    );
    return children;
  }
}

class _Stack extends StatelessWidget {
  const _Stack({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: children,
      );
}

class _Scroll extends StatelessWidget {
  const _Scroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: child,
      ),
    );
  }
}

/// Banners with planned pulls that are over.
class _Gone extends StatelessWidget {
  const _Gone({required this.names, required this.i18n, required this.onClear});

  final List<String> names;
  final NexusI18n i18n;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return RdCard.tile(
      key: const Key('gp-gone'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            i18n.t('gacha_planner.gone', {'names': names.join(', ')}),
            style: gachaPlannerLabel,
          ),
          RdButton(
            key: const Key('gp-gone-clear'),
            label: i18n.t('gacha_planner.gone.clear'),
            onPressed: onClear,
          ),
        ],
      ),
    );
  }
}
