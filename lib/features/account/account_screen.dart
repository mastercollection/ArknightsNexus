import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/account/account_import_service.dart';
import '../../services/account/yostar_account_client.dart';
import '../../services/roster_share_code.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../settings/settings_dialogs.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'account_providers.dart';
import 'account_widgets.dart';
import 'depot_section.dart';
import 'export_sheet.dart';
import 'missing_recruits_section.dart';
import 'profile_card.dart';
import 'roster_overview.dart';
import 'roster_share.dart';
import 'shared_roster_view.dart';
import 'stat_tiles_section.dart';

/// My Account, or with `?roster=<code>` the roster somebody shared.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  static const routeName = 'account';

  @override
  Widget build(BuildContext context) {
    final code =
        GoRouterState.of(context).uri.queryParameters[rosterCodeParameter];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: code == null ? const MyAccountView() : SharedRosterView(code: code),
    );
  }
}

/// Signs in to a Yostar game account (email code), copies its depot and
/// training into the user data and shows what was imported: the profile, the
/// roster's training, the stat tiles, missing recruits and the depot.
class MyAccountView extends ConsumerStatefulWidget {
  const MyAccountView({super.key});

  @override
  ConsumerState<MyAccountView> createState() => _MyAccountViewState();
}

class _MyAccountViewState extends ConsumerState<MyAccountView> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  YostarServer? _server;
  AccountImportService? _service;
  bool _codeSent = false;
  bool _busy = false;
  bool _loginOpen = false;
  String _error = '';

  /// Class the roster overview counts.
  String? _profession;

  NexusI18n get _i18n => ref.read(i18nProvider);

  @override
  void dispose() {
    _service?.close();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  YostarServer get _selectedServer =>
      _server ??
      YostarServer.ofRegion(ref.read(regionProvider)) ??
      YostarServer.kr;

  void _selectServer(YostarServer server) {
    if (server == _selectedServer) {
      return;
    }
    _service?.close();
    setState(() {
      _server = server;
      _service = null;
      _codeSent = false;
      _error = '';
    });
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      return;
    }
    _service?.close();
    final service = AccountImportService(
      _selectedServer,
      ref.read(userDataServiceProvider),
    );
    setState(() {
      _service = service;
      _busy = true;
      _error = '';
    });
    try {
      await service.sendCode(email);
      if (mounted) {
        setState(() => _codeSent = true);
        showNexusMessage(
          context,
          _i18n.t('account.login.codeSent', {'email': email}),
          type: NexusMessageType.success,
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = '$error');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _import() async {
    final service = _service;
    final code = _code.text.trim();
    if (service == null || code.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final result = await service.importAccount(_email.text, code);
      if (!mounted) {
        return;
      }
      ref.read(dataRevisionProvider.notifier).state++;
      service.close();
      setState(() {
        _service = null;
        _codeSent = false;
        _loginOpen = false;
        _code.clear();
      });
      showNexusMessage(
        context,
        _i18n.t('account.imported', {
          'operators': result.operators,
          'items': result.itemKinds,
          'plans': result.updatedPlans,
        }),
        type: NexusMessageType.success,
      );
    } catch (error) {
      if (mounted) {
        setState(() => _error = '$error');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _remove() async {
    final i18n = _i18n;
    final confirmed = await showSettingsConfirm(
      context: context,
      title: i18n.t('account.summary.remove'),
      message: i18n.t('account.summary.removeConfirm'),
      confirmText: i18n.t('common.confirm'),
      cancelText: i18n.t('common.cancel'),
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await ref.read(userDataServiceProvider).clearAccount();
      ref.read(dataRevisionProvider.notifier).state++;
    } catch (error) {
      if (mounted) {
        showNexusMessage(context, '$error', type: NexusMessageType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final account = ref.watch(accountProfileProvider);
    final profile = account.valueOrNull;
    final region = ref.watch(regionProvider);
    final gap = SizedBox(height: compact ? 12 : 16);

    final content = <Widget>[
      if (account.hasError) ...[
        RdNotice(
          text: '${account.error}',
          tone: RdNoticeTone.danger,
          showIcon: false,
        ),
        gap,
      ],
      if (profile != null) ..._profile(i18n, compact, gap),
      if (profile == null || _loginOpen) ...[
        _loginCard(i18n, compact),
        gap,
      ],
      if (profile != null) ..._roster(i18n, compact, gap),
      DepotSection(compact: compact),
      if (ref.watch(depotProvider).valueOrNull?.isEmpty == false) gap,
      OpenSharedRosterCard(i18n: i18n, compact: compact),
    ];
    if (profile != null && accountRegionOf(profile) != region) {
      final server = accountRegionOf(profile);
      content.insertAll(0, [
        RdNotice(
          key: const Key('account-other-region'),
          text: i18n.t('account.summary.otherRegion', {
            'account': server == null
                ? profile.region.toUpperCase()
                : regionLabels[server],
            'region': regionLabels[region],
          }),
        ),
        gap,
      ]);
    }

    final title = i18n.t('shell.nav.account');
    return compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RdPageHeader(title: title),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: content,
                  ),
                ),
              ),
            ],
          )
        : SafeArea(
            left: false,
            child: SingleChildScrollView(
              padding: rdPagePadding(context),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: accountPageWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(title, style: RdText.pageTitle),
                      ),
                      const SizedBox(height: 4),
                      Text(i18n.t('account.subtitle'), style: RdText.muted),
                      const SizedBox(height: 24),
                      ...content,
                    ],
                  ),
                ),
              ),
            ),
          );
  }

  List<Widget> _profile(NexusI18n i18n, bool compact, Widget gap) {
    final profile = ref.watch(accountProfileProvider).requireValue!;
    final roster = ref.watch(accountRosterProvider).valueOrNull;
    return [
      ProfileCard(
        profile: profile,
        roster: roster,
        i18n: i18n,
        compact: compact,
        onExport: roster == null
            ? null
            : () => unawaited(
                  showAccountExportSheet(
                    context,
                    profile: profile,
                    roster: roster,
                  ),
                ),
        onShare: () => unawaited(
          showRosterShareSheet(
            context,
            i18n: i18n,
            profile: profile,
            region: accountRegionOf(profile) ?? ref.read(regionProvider),
          ),
        ),
        onResync: () => setState(() {
          _loginOpen = !_loginOpen;
          _server ??= YostarServer.values
              .where((server) => server.region.value == profile.region)
              .firstOrNull;
        }),
        onRemove: _busy ? null : _remove,
      ),
      gap,
    ];
  }

  /// What needs the region's data next to the account.
  List<Widget> _roster(NexusI18n i18n, bool compact, Widget gap) {
    final state = ref.watch(accountRosterProvider).orLoading;
    final roster = state.valueOrNull;
    if (roster != null) {
      return [
        RosterOverviewCard(
          roster: roster,
          i18n: i18n,
          compact: compact,
          profession: _profession,
          onProfession: (value) => setState(() => _profession = value),
        ),
        gap,
        StatTilesSection(compact: compact),
        MissingRecruitsSection(compact: compact),
      ];
    }
    if (state.hasError) {
      return [
        ToolFailureView(
          i18n: i18n,
          error: state.error!,
          onRetry: _retry,
        ),
        gap,
      ];
    }
    if (state.isLoading) {
      return [RdToolLoading(i18n: i18n), gap];
    }
    return [NoRegionDataPanel(i18n: i18n, onRetry: _retry), gap];
  }

  void _retry() => ref.invalidate(regionSnapshotOfProvider);

  double _buttonHeight(bool compact) => compact ? 48 : 40;

  Widget _loginCard(NexusI18n i18n, bool compact) {
    const bodyStyle =
        TextStyle(fontSize: 13, height: 1.55, color: RdColors.text2);
    if (!accountImportSupported) {
      return AccountCard(
        compact: compact,
        title: i18n.t('account.login.title'),
        children: [
          RdNotice(text: i18n.t('account.login.webUnsupported')),
        ],
      );
    }
    final server = _selectedServer;
    final field = compact ? 48.0 : 40.0;
    final sendButton = RdButton(
      key: const Key('account-send-code'),
      label: i18n.t(
        _codeSent ? 'account.login.resendCode' : 'account.login.sendCode',
      ),
      onPressed: _busy ? null : _sendCode,
      height: field,
    );
    return AccountCard(
      compact: compact,
      title: i18n.t('account.login.title'),
      children: [
        Text(i18n.t('account.login.description'), style: bodyStyle),
        const SizedBox(height: 12),
        RdNotice(
          text: i18n.t('account.login.warning'),
          tone: RdNoticeTone.warn,
        ),
        const SizedBox(height: 16),
        _Label(i18n.t('account.login.server')),
        RdSelect<YostarServer>(
          label: i18n.t('account.login.server'),
          value: server,
          height: field,
          fontSize: compact ? 15 : 14,
          options: [
            for (final option in YostarServer.values)
              RdSelectOption(
                option,
                regionLabels[option.region] ?? option.name.toUpperCase(),
              ),
          ],
          onChanged: _busy ? (_) {} : _selectServer,
        ),
        const SizedBox(height: 12),
        _Label(i18n.t('account.login.email')),
        Row(
          children: [
            Expanded(
              child: AccountTextField(
                key: const Key('account-email'),
                controller: _email,
                height: field,
                hint: 'doctor@example.com',
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                enabled: !_busy,
                onSubmitted: (_) => _sendCode(),
              ),
            ),
            const SizedBox(width: 8),
            sendButton,
          ],
        ),
        const SizedBox(height: 12),
        _Label(i18n.t('account.login.code')),
        AccountTextField(
          key: const Key('account-code'),
          controller: _code,
          height: field,
          hint: '000000',
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          enabled: _codeSent && !_busy,
          onSubmitted: (_) => _import(),
        ),
        const SizedBox(height: 16),
        RdButton(
          key: const Key('account-import'),
          label: i18n.t(
            _busy && _codeSent
                ? 'account.login.importing'
                : 'account.login.submit',
          ),
          icon: Icons.download_outlined,
          variant: RdButtonVariant.primary,
          busy: _busy && _codeSent,
          onPressed: _codeSent && !_busy ? _import : null,
          height: _buttonHeight(compact),
          expand: true,
        ),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 12),
          RdNotice(
            text: _error,
            tone: RdNoticeTone.danger,
            showIcon: false,
          ),
        ],
        const SizedBox(height: 12),
        Text(i18n.t('account.login.privacy'), style: RdText.small),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ExcludeSemantics(
        child: Text(
          text,
          style: const TextStyle(fontSize: 12, color: RdColors.text3),
        ),
      ),
    );
  }
}
