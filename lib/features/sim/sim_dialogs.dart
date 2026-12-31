import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_overlays.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../settings/settings_dialogs.dart';
import '../../services/sim/sim_drawing.dart';
import '../../services/sim/sim_saved_layouts.dart';
import 'sim_layouts.dart';

/// Asks for a line of text: a layout's name, a label on the map.
///
/// [onSubmit] gets the text as it is kept ([simOneLine]) and completes with
/// what is wrong with it, or null, which closes the dialog. [onDelete] adds a
/// button that empties what is being edited.
Future<void> showSimTextDialog(
  BuildContext context, {
  required NexusI18n i18n,
  required String title,
  required String hint,
  required String confirm,
  required int maxLength,
  required Future<String?> Function(String text) onSubmit,
  String initial = '',
  VoidCallback? onDelete,
}) =>
    showRdSheet<void>(
      context: context,
      maxWidth: 440,
      builder: (_) => _TextDialog(
        i18n: i18n,
        title: title,
        hint: hint,
        confirm: confirm,
        maxLength: maxLength,
        onSubmit: onSubmit,
        initial: initial,
        onDelete: onDelete,
      ),
    );

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.i18n,
    required this.title,
    required this.hint,
    required this.confirm,
    required this.maxLength,
    required this.onSubmit,
    required this.initial,
    required this.onDelete,
  });

  final NexusI18n i18n;
  final String title;
  final String hint;
  final String confirm;
  final int maxLength;
  final Future<String?> Function(String text) onSubmit;
  final String initial;
  final VoidCallback? onDelete;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _line => simOneLine(_text.text, widget.maxLength);

  Future<void> _submit() async {
    final line = _line;
    if (_busy || line.isEmpty) {
      return;
    }
    setState(() => _busy = true);
    final error = await widget.onSubmit(line);
    if (!mounted) {
      return;
    }
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _error = error;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final sheet = RdSheetFrame.isSheet(context);
    final height = sheet ? 48.0 : 40.0;
    final frame = RdSheetFrame(
      title: widget.title,
      closeLabel: i18n.t('sim.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SimTextField(
            key: const Key('sim-text'),
            controller: _text,
            hint: widget.hint,
            label: widget.title,
            height: height,
            maxLength: widget.maxLength,
            autofocus: true,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => unawaited(_submit()),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 10),
            RdNotice(text: error, tone: RdNoticeTone.danger),
          ],
          const SizedBox(height: 14),
          Row(
            spacing: 8,
            children: [
              if (widget.onDelete case final onDelete?)
                RdButton(
                  key: const Key('sim-text-delete'),
                  label: i18n.t('sim.delete'),
                  icon: Icons.delete_outline,
                  variant: RdButtonVariant.danger,
                  height: height,
                  onPressed: () {
                    onDelete();
                    Navigator.of(context).pop();
                  },
                ),
              Expanded(
                child: RdButton(
                  key: const Key('sim-text-confirm'),
                  label: widget.confirm,
                  variant: RdButtonVariant.primary,
                  height: height,
                  expand: true,
                  onPressed: _busy || _line.isEmpty
                      ? null
                      : () => unawaited(_submit()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    // A bottom sheet stands on the keyboard by itself, a dialog does not.
    return sheet
        ? frame
        : Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: frame,
          );
  }
}

/// One line of text in the look of the redesign's fields. [maxLength] stops
/// the typing there and shows how much room is left.
class SimTextField extends StatelessWidget {
  const SimTextField({
    required this.controller,
    required this.hint,
    required this.label,
    required this.height,
    this.maxLength,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String hint;

  /// Names the field for screen readers.
  final String label;
  final double height;
  final int? maxLength;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final maxLength = this.maxLength;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: RdColors.field,
        borderRadius: BorderRadius.circular(RdRadii.control),
        border: Border.all(color: RdColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: RdFieldSemantics(
              label: label,
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                autocorrect: false,
                inputFormatters: [
                  if (maxLength != null)
                    LengthLimitingTextInputFormatter(maxLength),
                ],
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                style: const TextStyle(fontSize: 15, color: RdColors.text),
                cursorColor: RdColors.accent,
                textAlignVertical: TextAlignVertical.center,
                decoration: rdBoxedInput(
                  height: height,
                  left: 14,
                  right: maxLength == null ? 14 : 10,
                  hintText: hint,
                  hintStyle:
                      const TextStyle(fontSize: 15, color: RdColors.text3),
                ),
              ),
            ),
          ),
          if (maxLength != null)
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (_, value, __) => ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Text(
                    '${value.text.characters.length}/$maxLength',
                    style: RdText.mono(fontSize: 12, color: RdColors.muted),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Copies [text] and says so with [done]; a browser that refuses the
/// clipboard shows the text for copying by hand.
Future<void> copySimText(
  BuildContext context,
  NexusI18n i18n,
  String text, {
  required String done,
}) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } catch (_) {
    if (context.mounted) {
      await showSettingsAlert(
        context: context,
        title: i18n.t('sim.copy.failed.title'),
        message: i18n.t('sim.copy.failed'),
        confirmText: i18n.t('sim.close'),
        detail: text,
      );
    }
    return;
  }
  if (context.mounted) {
    showNexusMessage(context, done, type: NexusMessageType.success);
  }
}

/// What to tell the user of a change that did not work; null for one that
/// did.
String? simLayoutsProblem(NexusI18n i18n, SimLayoutsResult result) =>
    switch (result) {
      SimLayoutsResult.done => null,
      SimLayoutsResult.full =>
        i18n.t('sim.layouts.full', {'max': simMaxLayouts}),
      SimLayoutsResult.tooLarge => i18n.t('sim.layouts.tooLarge'),
      SimLayoutsResult.nameTaken => i18n.t('sim.layouts.nameTaken'),
      SimLayoutsResult.failed => i18n.t('sim.layouts.failed'),
    };
