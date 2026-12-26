import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/roster_share_code.dart';
import '../../services/share_code.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'account_widgets.dart';
import 'roster.dart';

/// `/account?roster=<code>`: the account page with somebody's roster.
String sharedRosterLocation(String code) => Uri(
      path: '/account',
      queryParameters: {rosterCodeParameter: code},
    ).toString();

String shareCodeErrorText(NexusI18n i18n, ShareCodeError error) =>
    i18n.t('account.shared.error.${error.name}');

/// Offers the roster of [profile] as a link and as a code.
Future<void> showRosterShareSheet(
  BuildContext context, {
  required NexusI18n i18n,
  required AccountProfile profile,
  required RegionCode region,
}) async {
  String? code;
  ShareCodeError? error;
  try {
    code = encodeRosterCode(
      SharedRoster(region: region, operators: profile.operators),
    );
  } on ShareCodeException catch (exception) {
    error = exception.error;
  }
  final preview = await showRdSheet<bool>(
    context: context,
    builder: (context) {
      final height = RdSheetFrame.isSheet(context) ? 48.0 : 40.0;
      return RdSheetFrame(
        title: i18n.t('account.share.open'),
        closeLabel: i18n.t('common.close'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              i18n.t('account.share.contents', {
                'count': countOperators(profile.operators),
              }),
              style: RdText.secondary,
            ),
            const SizedBox(height: 12),
            if (code == null)
              RdNotice(
                text: shareCodeErrorText(i18n, error!),
                tone: RdNoticeTone.danger,
              )
            else ...[
              RdInset(
                child: Text(
                  code,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.mono(fontSize: 12, color: RdColors.text3),
                ),
              ),
              const SizedBox(height: 12),
              RdButton(
                key: const Key('roster-copy-link'),
                label: i18n.t('account.share.copyLink'),
                icon: Icons.link,
                variant: RdButtonVariant.primary,
                height: height,
                expand: true,
                onPressed: () => copyAccountText(
                  context,
                  i18n,
                  '${shareCodeLink('/account', rosterCodeParameter, code!)}',
                  done: i18n.t('account.share.linkCopied'),
                ),
              ),
              const SizedBox(height: 8),
              RdButton(
                key: const Key('roster-copy-code'),
                label: i18n.t('account.share.copyCode'),
                icon: Icons.copy,
                variant: RdButtonVariant.tonal,
                height: height,
                expand: true,
                onPressed: () => copyAccountText(
                  context,
                  i18n,
                  code!,
                  done: i18n.t('account.share.codeCopied'),
                ),
              ),
              const SizedBox(height: 8),
              RdButton(
                key: const Key('roster-preview'),
                label: i18n.t('account.share.preview'),
                icon: Icons.visibility_outlined,
                variant: RdButtonVariant.ghost,
                height: height,
                expand: true,
                onPressed: () => Navigator.of(context).pop(true),
              ),
              const SizedBox(height: 8),
              Text(i18n.t('account.share.note'), style: RdText.small),
            ],
          ],
        ),
      );
    },
  );
  if ((preview ?? false) && context.mounted) {
    await context.push(sharedRosterLocation(code!));
  }
}

/// Takes a pasted link or code and opens the roster in it. The Android app
/// opens no web links, so this is how a link gets into it.
class OpenSharedRosterCard extends StatefulWidget {
  const OpenSharedRosterCard({
    required this.i18n,
    required this.compact,
    super.key,
  });

  final NexusI18n i18n;
  final bool compact;

  @override
  State<OpenSharedRosterCard> createState() => _OpenSharedRosterCardState();
}

class _OpenSharedRosterCardState extends State<OpenSharedRosterCard> {
  final _input = TextEditingController();
  ShareCodeError? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _open() {
    if (_input.text.trim().isEmpty) {
      return;
    }
    final code = findShareCode(_input.text, parameter: rosterCodeParameter);
    try {
      if (code == null) {
        throw const ShareCodeException(ShareCodeError.malformed);
      }
      decodeRosterCode(code);
    } on ShareCodeException catch (exception) {
      setState(() => _error = exception.error);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    _input.clear();
    context.push(sharedRosterLocation(code));
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final height = widget.compact ? 48.0 : 40.0;
    return AccountCard(
      compact: widget.compact,
      title: i18n.t('account.openShared.title'),
      description: i18n.t('account.openShared.description'),
      children: [
        Row(
          children: [
            Expanded(
              child: AccountTextField(
                key: const Key('roster-paste'),
                controller: _input,
                height: height,
                hint: i18n.t('account.openShared.hint'),
                semanticLabel: i18n.t('account.openShared.title'),
                onSubmitted: (_) => _open(),
              ),
            ),
            const SizedBox(width: 8),
            RdButton(
              key: const Key('roster-open'),
              label: i18n.t('account.openShared.open'),
              height: height,
              onPressed: _open,
            ),
          ],
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 10),
          RdNotice(
            text: shareCodeErrorText(i18n, error),
            tone: RdNoticeTone.danger,
          ),
        ],
      ],
    );
  }
}
