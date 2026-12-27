import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/plan_share_code.dart';
import '../../services/share_code.dart';
import '../../ui/nexus_overlays.dart';
import '../../ui/redesign/rd_widgets.dart';

const _dialogMaxHeight = 640.0;

/// What is wrong with a plan code, for the user.
String planShareErrorText(NexusI18n i18n, ShareCodeError error) => i18n.t(
      switch (error) {
        ShareCodeError.malformed => 'rd.plan.share.error.malformed',
        ShareCodeError.wrongKind => 'rd.plan.share.error.wrongKind',
        ShareCodeError.newerVersion => 'rd.plan.share.error.newerVersion',
        ShareCodeError.tooLarge => 'rd.plan.share.error.tooLarge',
      },
    );

/// Offers the plan as a link and a code, and a field for those of others.
/// Completes with the pasted plan when the user asks to see it.
Future<List<PlanShareEntry>?> showPlanShareSheet(
  BuildContext context, {
  required List<PlanShareEntry> entries,
  bool incomplete = false,
  VoidCallback? onPicture,
}) {
  return showRdSheet<List<PlanShareEntry>>(
    context: context,
    maxWidth: 520,
    dialogMaxHeight: _dialogMaxHeight,
    builder: (_) => PlanShareSheet(
      entries: entries,
      incomplete: incomplete,
      onPicture: onPicture,
    ),
  );
}

class PlanShareSheet extends ConsumerStatefulWidget {
  const PlanShareSheet({
    required this.entries,
    this.incomplete = false,
    this.onPicture,
    super.key,
  });

  /// The targets of the user's plan; empty when nothing is planned.
  final List<PlanShareEntry> entries;

  /// Whether operators of the plan are missing in [entries], because their
  /// data is not loaded. A code would leave them out, so none is offered.
  final bool incomplete;

  /// Shows the plan as a picture; called once this sheet is closed. Null
  /// where there is nothing to draw.
  final VoidCallback? onPicture;

  @override
  ConsumerState<PlanShareSheet> createState() => _PlanShareSheetState();
}

class _PlanShareSheetState extends ConsumerState<PlanShareSheet> {
  final _controller = TextEditingController();

  /// Null when the plan is empty or not loaded, or no code can hold it.
  String? _code;

  /// Text the clipboard did not take, to be copied by hand.
  String? _manualCopy;
  String? _pasteError;

  @override
  void initState() {
    super.initState();
    if (widget.entries.isNotEmpty && !widget.incomplete) {
      try {
        _code = encodePlanShareCode(widget.entries);
      } on ShareCodeException {
        _code = null;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _copy(String text, String doneKey) async {
    final i18n = ref.read(i18nProvider);
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      // A browser may refuse the clipboard.
      if (mounted) {
        setState(() => _manualCopy = text);
      }
      return;
    }
    if (mounted) {
      setState(() => _manualCopy = null);
      showNexusMessage(
        context,
        i18n.t(doneKey),
        type: NexusMessageType.success,
      );
    }
  }

  void _preview() {
    final i18n = ref.read(i18nProvider);
    final code = findPlanShareCode(_controller.text);
    if (code == null) {
      setState(() => _pasteError = i18n.t('rd.plan.share.error.notFound'));
      return;
    }
    try {
      Navigator.of(context).pop(decodePlanShareCode(code));
    } on ShareCodeException catch (error) {
      setState(() => _pasteError = planShareErrorText(i18n, error.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final height = compact ? 44.0 : 40.0;
    final code = _code;
    final manualCopy = _manualCopy;
    final pasteError = _pasteError;

    final frame = RdSheetFrame(
      title: i18n.t('rd.plan.share.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      closeKey: const Key('plan-share-close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          RdHeading(
            i18n.t('rd.plan.share.export'),
            description: i18n.t('rd.plan.share.exportHint'),
            descriptionStyle: RdText.caption,
          ),
          const SizedBox(height: 10),
          if (code == null)
            RdNotice(
              key: const Key('plan-share-none'),
              text: i18n.t(
                widget.incomplete
                    ? 'rd.plan.share.notLoaded'
                    : widget.entries.isEmpty
                        ? 'rd.plan.share.empty'
                        : 'rd.plan.share.tooLarge',
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: RdButton(
                    key: const Key('plan-share-copy-link'),
                    label: i18n.t('rd.plan.share.copyLink'),
                    icon: Icons.link,
                    variant: RdButtonVariant.primary,
                    height: height,
                    expand: true,
                    onPressed: () => _copy(
                      '${planShareLink(code)}',
                      'rd.plan.share.linkCopied',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RdButton(
                    key: const Key('plan-share-copy-code'),
                    label: i18n.t('rd.plan.share.copyCode'),
                    icon: Icons.copy,
                    height: height,
                    expand: true,
                    onPressed: () => _copy(code, 'rd.plan.share.codeCopied'),
                  ),
                ),
              ],
            ),
          if (manualCopy != null) ...[
            const SizedBox(height: 10),
            RdNotice(
              text: i18n.t('rd.plan.share.copyFailed'),
              tone: RdNoticeTone.warn,
            ),
            const SizedBox(height: 8),
            RdInset(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 120),
                child: SingleChildScrollView(
                  child: SelectableText(
                    manualCopy,
                    key: const Key('plan-share-manual'),
                    style: RdText.mono(fontSize: 12),
                  ),
                ),
              ),
            ),
          ],
          if (widget.onPicture case final onPicture?) ...[
            const SizedBox(height: 10),
            RdButton(
              key: const Key('plan-share-picture'),
              label: i18n.t('rd.plan.picture.action'),
              icon: Icons.image_outlined,
              height: height,
              expand: true,
              onPressed: () {
                Navigator.of(context).pop();
                onPicture();
              },
            ),
            const SizedBox(height: 6),
            Text(i18n.t('rd.plan.picture.actionHint'), style: RdText.caption),
          ],
          const SizedBox(height: 20),
          RdHeading(
            i18n.t('rd.plan.share.import'),
            description: i18n.t('rd.plan.share.importHint'),
            descriptionStyle: RdText.caption,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: RdColors.field,
              borderRadius: BorderRadius.circular(RdRadii.control),
              border: Border.all(
                color:
                    pasteError == null ? RdColors.border : RdColors.dangerLine,
              ),
            ),
            child: TextField(
              key: const Key('plan-share-field'),
              controller: _controller,
              minLines: 2,
              maxLines: 4,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 13, color: RdColors.text),
              cursorColor: RdColors.accent,
              onChanged: (_) => setState(() => _pasteError = null),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: i18n.t('rd.plan.share.field'),
                hintStyle: const TextStyle(fontSize: 13, color: RdColors.text3),
              ),
            ),
          ),
          if (pasteError != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                pasteError,
                key: const Key('plan-share-error'),
                style:
                    const TextStyle(fontSize: 13, color: RdColors.dangerText),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: RdButton(
              key: const Key('plan-share-preview'),
              label: i18n.t('rd.plan.share.preview'),
              variant: RdButtonVariant.tonal,
              height: height,
              expand: compact,
              onPressed: _controller.text.trim().isEmpty ? null : _preview,
            ),
          ),
        ],
      ),
    );
    if (RdSheetFrame.isSheet(context)) {
      return frame;
    }
    // A bottom sheet stands on the keyboard by itself, a dialog does not. It
    // is centred, so the keyboard first fills the room below it.
    final media = MediaQuery.of(context);
    final below = math.max(16.0, (media.size.height - _dialogMaxHeight) / 2);
    return Padding(
      padding: EdgeInsets.only(
        bottom: math.max(0.0, media.viewInsets.bottom - below + 16),
      ),
      child: frame,
    );
  }
}
