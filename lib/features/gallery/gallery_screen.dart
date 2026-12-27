import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'gallery_tool.dart';

/// `/tools/gallery`: a placeholder that W3-GALLERY replaces.
class GalleryScreen extends ConsumerWidget {
  const GalleryScreen({super.key});

  static const routeName = 'gallery';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(galleryTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      child: RdToolLoading(i18n: i18n),
    );
  }
}
