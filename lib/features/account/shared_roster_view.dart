import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/roster_share_code.dart';
import '../../services/share_code.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'account_widgets.dart';
import 'roster.dart';
import 'roster_operators_sheet.dart';
import 'roster_overview.dart';
import 'roster_share.dart';

/// Somebody else's roster, read out of [code]. It is only shown: nothing of
/// it is stored, and the own account stays as it is.
class SharedRosterView extends ConsumerStatefulWidget {
  const SharedRosterView({required this.code, super.key});

  final String code;

  @override
  ConsumerState<SharedRosterView> createState() => _SharedRosterViewState();
}

class _SharedRosterViewState extends ConsumerState<SharedRosterView> {
  SharedRoster? _shared;
  ShareCodeError? _error;
  String? _profession;

  /// What [_roster] was made of: the region's operators and whether the
  /// unreleased ones are shown.
  (List<OperatorDetail>, bool)? _source;
  Roster? _roster;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(SharedRosterView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code) {
      _decode();
    }
  }

  void _decode() {
    _shared = null;
    _error = null;
    _source = null;
    _roster = null;
    try {
      _shared = decodeRosterCode(widget.code);
    } on ShareCodeException catch (exception) {
      _error = exception.error;
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/account');
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final title = i18n.t('account.shared.title');
    final side = compact ? 16.0 : 0.0;
    final slivers = _content(i18n, compact);
    final backButton = RdButton(
      key: const Key('shared-roster-back'),
      label: i18n.t('account.shared.back'),
      icon: Icons.arrow_back,
      variant: RdButtonVariant.tonal,
      height: compact ? 48 : 40,
      expand: compact,
      onPressed: _back,
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdPageHeader(
            title: title,
            onBack: _back,
            backTooltip: i18n.t('account.shared.back'),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 16, side, 20),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      slivers.first,
                      const SliverToBoxAdapter(child: SizedBox(height: 12)),
                      SliverToBoxAdapter(child: backButton),
                      ...slivers.skip(1),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
    final padding = rdPagePadding(context);
    return SafeArea(
      left: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final free = constraints.maxWidth - padding.horizontal;
          final rest = free > accountPageWidth ? free - accountPageWidth : 0.0;
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: padding.copyWith(right: padding.right + rest),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(title, style: RdText.pageTitle),
                            ),
                          ),
                          const SizedBox(width: 16),
                          backButton,
                        ],
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    ...slivers,
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The first sliver says what is shown, or why nothing is.
  List<Widget> _content(NexusI18n i18n, bool compact) {
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    final shared = _shared;
    if (shared == null) {
      return [
        box(
          RdStatePanel(
            key: const Key('shared-roster-error'),
            kind: RdStateKind.error,
            title: i18n.t('account.shared.error.title'),
            message: shareCodeErrorText(
              i18n,
              _error ?? ShareCodeError.malformed,
            ),
          ),
        ),
      ];
    }
    final snapshot = ref.watch(regionSnapshotProvider).orLoading;
    if (snapshot.isLoading && !snapshot.hasValue) {
      return [box(RdToolLoading(i18n: i18n))];
    }
    if (snapshot.hasError) {
      return [
        box(
          ToolFailureView(
            i18n: i18n,
            error: snapshot.error!,
            onRetry: () => ref.invalidate(regionSnapshotOfProvider),
          ),
        ),
      ];
    }
    final operators = snapshot.valueOrNull?.operators;
    if (operators == null) {
      return [
        box(
          NoRegionDataPanel(
            i18n: i18n,
            onRetry: () => ref.invalidate(regionSnapshotOfProvider),
          ),
        ),
      ];
    }
    final source = (operators, ref.watch(includeUnreleasedProvider));
    if (_source != source) {
      _source = source;
      _roster = Roster.of(
        operators,
        shared.operators,
        includeUnreleased: source.$2,
      );
    }
    final roster = _roster!;
    final region = ref.watch(regionProvider);
    final shown = sortedByTraining([
      for (final operator in roster.owned)
        if (_profession == null || operator.detail.profession == _profession)
          operator,
    ]);
    final gap = SizedBox(height: compact ? 12 : 16);
    return [
      box(
        RdNotice(
          key: const Key('shared-roster-notice'),
          text: i18n.t('account.shared.notice', {
            'server': regionLabels[shared.region],
            'count': countOperators(shared.operators),
          }),
        ),
      ),
      box(gap),
      if (shared.region != region) ...[
        box(
          RdNotice(
            text: i18n.t('account.summary.otherRegion', {
              'account': regionLabels[shared.region],
              'region': regionLabels[region],
            }),
            tone: RdNoticeTone.warn,
          ),
        ),
        box(gap),
      ],
      box(
        RosterOverviewCard(
          roster: roster,
          i18n: i18n,
          compact: compact,
          profession: _profession,
          onProfession: (value) => setState(() => _profession = value),
        ),
      ),
      box(gap),
      box(
        RdHeading(
          i18n.t('account.shared.operators', {'count': shown.length}),
        ),
      ),
      box(const SizedBox(height: 10)),
      if (shown.isEmpty)
        box(Text(i18n.t('account.tiles.none'), style: RdText.muted))
      else
        SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: compact ? 480 : 380,
            mainAxisExtent: MediaQuery.textScalerOf(context)
                .scale(RosterOperatorTile.height)
                .clamp(RosterOperatorTile.height, 200)
                .toDouble(),
            mainAxisSpacing: compact ? 6 : 8,
            crossAxisSpacing: 8,
          ),
          itemCount: shown.length,
          itemBuilder: (context, index) {
            final operator = shown[index];
            return RosterOperatorTile(
              key: ValueKey('shared-operator-${operator.detail.id}'),
              operator: operator,
              i18n: i18n,
              onTap: () => context.push(
                '/operators/${Uri.encodeComponent(operator.detail.id)}',
              ),
            );
          },
        ),
    ];
  }
}
