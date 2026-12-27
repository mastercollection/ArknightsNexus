import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../i18n/nexus_i18n.dart';
import '../../../services/text_recognizer.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'tag_reader_sheet.dart';

/// Opens the reader of recruitment tags, on the recruitment page beside the
/// heading of the tags.
class TagReaderButton extends ConsumerWidget {
  const TagReaderButton({super.key});

  /// The button; null where pictures cannot be read, so that the page leaves
  /// no gap for it. The page watches with [ref] what this reads.
  static Widget? maybeOf(WidgetRef ref) =>
      ref.watch(textRecognizerProvider) == null
          ? null
          : const TagReaderButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RdIconButton(
      key: const Key('tag-reader-open'),
      icon: Icons.document_scanner_outlined,
      tooltip: ref.watch(i18nProvider).t('recruit_reader.title'),
      size: 36,
      iconSize: 18,
      onPressed: () => showTagReaderSheet(context),
    );
  }
}
