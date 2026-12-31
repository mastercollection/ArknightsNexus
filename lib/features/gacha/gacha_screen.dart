import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_engine.dart';
import '../../services/user_data_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/operator_obtain.dart';
import 'gacha_banner_card.dart';
import 'gacha_help_sheet.dart';
import 'gacha_providers.dart';
import 'gacha_results.dart';
import 'gacha_tool.dart';

/// The headhunting simulator: the banner on one side, what it gave on the
/// other. With [poolId] (a link) it opens on that banner, whether or not it
/// is over or released.
class GachaScreen extends ConsumerStatefulWidget {
  const GachaScreen({this.poolId, super.key});

  static const routeName = 'gacha';

  final String? poolId;

  @override
  ConsumerState<GachaScreen> createState() => _GachaScreenState();
}

class _GachaScreenState extends ConsumerState<GachaScreen> {
  late final UserDataService _userData = ref.read(userDataServiceProvider);

  /// The data the page has chosen its banner for; null until it has.
  GachaData? _opened;
  GachaData? _opening;

  /// The link this page already followed.
  String? _followed;

  /// Whether the user chose another banner after that. Until then the link
  /// is followed again when another region was looked at in between.
  bool _leftLink = false;

  /// Whether the link names no banner of the region; until one is chosen.
  bool _unknownPool = false;

  /// The settings as the user file has them.
  String? _stored;
  GachaPlay _play = const GachaPlay();

  @override
  void initState() {
    super.initState();
    // Read while `ref` can be used: the settings are written on dispose.
    _userData;
  }

  @override
  void didUpdateWidget(GachaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.poolId != widget.poolId) {
      _opened = null;
      _leftLink = false;
    }
  }

  @override
  void dispose() {
    final settings = _play.setup.toJson();
    if (_play.touched && jsonEncode(settings) != _stored) {
      unawaited(
        // The next visit then opens as this one did.
        _userData.writeToolState(gachaTool.id, settings).catchError((_) {}),
      );
    }
    super.dispose();
  }

  /// Chooses the banner once the data is there: the linked one, else the
  /// one of this session, else the settings of the last visit, else an open
  /// banner.
  Future<void> _open(GachaView view) async {
    if (identical(_opened, view.data) || identical(_opening, view.data)) {
      return;
    }
    _opening = view.data;
    Map<String, Object?>? saved;
    try {
      saved = await _userData.readToolState(gachaTool.id);
    } catch (_) {
      // Unreadable settings are no reason to keep the page closed.
    }
    if (!mounted || !identical(_opening, view.data)) {
      return;
    }
    _opening = null;
    _stored ??= saved == null ? null : jsonEncode(saved);

    final notifier = ref.read(gachaPlayProvider.notifier);
    final play = ref.read(gachaPlayProvider);
    final link = widget.poolId?.trim() ?? '';
    // A banner chosen after it stays when the data is read again.
    final follow =
        link.isNotEmpty && (_followed != link || (!_leftLink && !play.touched));
    final linked = follow ? view.data.pool(link) : null;
    if (follow) {
      _followed = link;
    }
    if (linked != null) {
      if (play.setup.poolId != linked.id) {
        notifier.choosePool(linked);
      }
    } else if (!play.touched) {
      final setup = GachaSetup.tryParse(saved);
      final first = gachaFirstPool(view.data, _now());
      notifier.configure(
        setup != null
            ? gachaKnownSetup(view, setup)
            : first != null
                ? GachaSetup.ofPool(first)
                : const GachaSetup(),
        touched: false,
      );
    }
    setState(() {
      _opened = view.data;
      _unknownPool = follow && linked == null;
    });
  }

  int _now() => ref.read(gachaClockProvider)().millisecondsSinceEpoch ~/ 1000;

  void _openOperator(String operatorId) =>
      context.push('/operators/${Uri.encodeComponent(operatorId)}');

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final view = ref.watch(gachaViewProvider);
    _play = ref.watch(gachaPlayProvider);
    ref.listen(gachaPlayProvider, (previous, next) {
      if (_unknownPool && !identical(previous?.setup, next.setup)) {
        setState(() => _unknownPool = false);
      }
      if (_followed != null && next.touched && next.setup.poolId != _followed) {
        _leftLink = true;
      }
    });
    ref.listen(userDataRevisionProvider, (_, __) {
      // Opens again, with the imported settings.
      setState(() {
        _opened = null;
        _opening = null;
        _stored = null;
      });
    });
    final value = view.valueOrNull;
    if (value != null) {
      unawaited(Future.microtask(() => mounted ? _open(value) : null));
    }

    final Widget body;
    if (view.hasError && !view.isLoading) {
      body = _Padded(
        child: ToolFailureView(
          i18n: i18n,
          error: view.error!,
          onRetry: () => ref.invalidate(gachaDataOfProvider),
        ),
      );
    } else if (value == null || !identical(_opened, value.data)) {
      body = _Padded(child: RdToolLoading(i18n: i18n));
    } else {
      final page = _Page(
        view: value,
        play: _play,
        i18n: i18n,
        now: _now(),
        unknownPool: _unknownPool,
        onOpenOperator: _openOperator,
      );
      body = context.rdLayout == RdLayout.expanded
          ? _TwoPanes(page: page)
          : _OnePane(page: page);
    }

    return RdToolPage(
      title: i18n.t(gachaTool.titleKey),
      subtitle: i18n.t(gachaTool.summaryKey),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [
        if (value != null)
          RdIconButton(
            key: const Key('gacha-help'),
            icon: Icons.help_outline,
            tooltip: i18n.t('gacha.help.title'),
            onPressed: () => showGachaHelpSheet(context, value),
          ),
      ],
      child: body,
    );
  }
}

class _Padded extends StatelessWidget {
  const _Padded({required this.child});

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

/// What both layouts are made of.
class _Page {
  const _Page({
    required this.view,
    required this.play,
    required this.i18n,
    required this.now,
    required this.onOpenOperator,
    this.unknownPool = false,
  });

  final GachaView view;
  final GachaPlay play;
  final NexusI18n i18n;
  final int now;
  final bool unknownPool;
  final ValueChanged<String> onOpenOperator;

  List<Widget> banner() => [
        if (unknownPool) ...[
          RdNotice(
            text: i18n.t('gacha.pool.unknown'),
            tone: RdNoticeTone.warn,
          ),
          const SizedBox(height: 12),
        ],
        GachaBannerCard(view: view, play: play, i18n: i18n, now: now),
      ];

  Widget status() => GachaStatusCard(view: view, play: play, i18n: i18n);

  Widget results() => GachaResults(
        view: view,
        play: play,
        i18n: i18n,
        onOpenOperator: onOpenOperator,
      );
}

/// Phones and narrow windows: one list, with the pull buttons under it so
/// they stay in reach.
class _OnePane extends StatefulWidget {
  const _OnePane({required this.page});

  final _Page page;

  @override
  State<_OnePane> createState() => _OnePaneState();
}

class _OnePaneState extends State<_OnePane> {
  final _statusKey = GlobalKey();

  @override
  void didUpdateWidget(_OnePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Pulled: show the numbers and what came, not the banner's settings.
    final pulled = widget.page.play.pulls.length;
    if (widget.page.play.batch.isNotEmpty &&
        !identical(widget.page.play.batch, oldWidget.page.play.batch) &&
        pulled > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _statusKey.currentContext;
        if (target != null && target.mounted) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const Key('gacha-list'),
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...page.banner(),
                const SizedBox(height: 12),
                KeyedSubtree(key: _statusKey, child: page.status()),
                const SizedBox(height: 16),
                page.results(),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: RdColors.hairline)),
          ),
          child: GachaPullBar(
            view: page.view,
            play: page.play,
            i18n: page.i18n,
          ),
        ),
      ],
    );
  }
}

/// Wide windows: the banner and the buttons stay beside the results.
class _TwoPanes extends StatelessWidget {
  const _TwoPanes({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 440,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: page.banner(),
            ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              page.status(),
              const SizedBox(height: 12),
              GachaPullBar(view: page.view, play: page.play, i18n: page.i18n),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  key: const Key('gacha-list'),
                  padding: const EdgeInsets.only(bottom: 24),
                  child: page.results(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
