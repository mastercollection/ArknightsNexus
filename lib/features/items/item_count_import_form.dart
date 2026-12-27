import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';

/// Body of the JSON import dialog.
class ItemCountImportForm extends ConsumerStatefulWidget {
  const ItemCountImportForm({
    required this.importing,
    required this.onCancel,
    required this.onSubmit,
    super.key,
  });

  final ValueListenable<bool> importing;
  final VoidCallback onCancel;
  final Future<void> Function(String payload) onSubmit;

  @override
  ConsumerState<ItemCountImportForm> createState() =>
      _ItemCountImportFormState();
}

class _ItemCountImportFormState extends ConsumerState<ItemCountImportForm> {
  final _payload = TextEditingController();

  @override
  void dispose() {
    _payload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final radius = BorderRadius.circular(RdRadii.control);
    return ValueListenableBuilder<bool>(
      valueListenable: widget.importing,
      builder: (context, importing, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            i18n.t('itemsPage.importDialog.description'),
            style: TextStyle(
              fontSize: compact ? 13 : 14,
              height: 1.6,
              color: compact ? RdColors.secondary : RdColors.secondary2,
            ),
          ),
          SizedBox(height: compact ? 12 : 16),
          Stack(
            children: [
              RdFieldSemantics(
                label: i18n.t('rd.items.importLabel'),
                child: TextField(
                  controller: _payload,
                  enabled: !importing,
                  minLines: 10,
                  maxLines: 10,
                  keyboardType: TextInputType.multiline,
                  cursorColor: RdColors.accent,
                  style: RdText.mono(fontSize: 13).copyWith(height: 1.6),
                  decoration: InputDecoration(
                    hintText: i18n.t('itemsPage.importDialog.placeholder'),
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: RdColors.placeholder,
                    ),
                    filled: true,
                    fillColor:
                        compact ? RdColors.sheetOption : RdColors.surface3,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: const BorderSide(color: RdColors.white14),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: const BorderSide(color: RdColors.white14),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: const BorderSide(color: RdColors.white14),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: const BorderSide(color: RdColors.accent),
                    ),
                  ),
                ),
              ),
              if (importing)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: RdColors.disabledVeil,
                        borderRadius: radius,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: compact ? 12 : 16),
          Text(
            i18n.t('rd.items.importExample'),
            style: const TextStyle(fontSize: 12, color: RdColors.muted),
          ),
          SizedBox(height: compact ? 12 : 16),
          Row(
            children: [
              if (importing)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    i18n.t('rd.items.importing'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: RdColors.link,
                    ),
                  ),
                ),
              const Spacer(),
              RdButton(
                label: i18n.t('common.cancel'),
                variant: RdButtonVariant.ghost,
                onPressed: importing ? null : widget.onCancel,
              ),
              const SizedBox(width: 8),
              RdButton(
                label: i18n.t('itemsPage.actions.applyImport'),
                variant: RdButtonVariant.primary,
                busy: importing,
                onPressed: importing
                    ? null
                    : () => unawaited(widget.onSubmit(_payload.text)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
