import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedContentDescription, unreleasedLabel;
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import 'outfit_widgets.dart';
import 'skins_format.dart';
import 'skins_providers.dart';

/// The art of an operator the pages show: the operator's own, then the
/// outfits, newest first. Outfits the region does not have yet follow the
/// preference; the art of an operator it does not have is always there,
/// because its page was opened on purpose.
({List<OperatorArt> arts, List<Outfit> outfits}) operatorSkinArts(
  SkinsData data,
  String operatorId, {
  required bool includeUnreleased,
}) {
  final arts = data.artsOf(operatorId);
  final unreleasedOperator =
      arts.isNotEmpty && arts.every((art) => art.isUnreleased);
  return (
    arts: arts,
    outfits: [
      for (final outfit in data.outfitsOf(operatorId))
        if (includeUnreleased || unreleasedOperator || !outfit.isUnreleased)
          outfit,
    ],
  );
}

/// Every art of one operator with the details of the outfits: the section of
/// the operator page and `/tools/skins?operator=`.
class OperatorOutfits extends ConsumerWidget {
  const OperatorOutfits({
    required this.operatorId,
    required this.operatorName,
    super.key,
  });

  final String operatorId;

  /// Beside the name of an art in the viewer.
  final String operatorName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(skinsDataProvider).orLoading;
    if (!async.hasValue) {
      return async.hasError
          ? ToolFailureView(
              i18n: i18n,
              error: async.error!,
              onRetry: () => retrySkinsData(ref),
            )
          : RdToolLoading(i18n: i18n);
    }
    final data = async.requireValue;
    final (:arts, :outfits) = operatorSkinArts(
      data,
      operatorId,
      includeUnreleased: ref.watch(includeUnreleasedProvider),
    );
    if (arts.isEmpty && outfits.isEmpty) {
      return RdStatePanel(
        kind: RdStateKind.empty,
        title: i18n.t('skins.arts.none'),
      );
    }
    final clock = ref.watch(skinsClockProvider);
    final all = <SkinArt>[...arts, ...outfits];
    void open(SkinArt art) => showSkinArts(
          context,
          i18n: i18n,
          operatorName: operatorName,
          arts: all,
          index: all.indexOf(art),
        );
    // The page is complete without the texts, so they neither hold it up
    // nor replace it when they fail.
    final texts = outfits.isEmpty ? null : ref.watch(skinTextsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (arts.isNotEmpty) ...[
          RdHeading(i18n.t('skins.arts.title')),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final art in arts)
                _ArtTile(i18n: i18n, art: art, onOpen: () => open(art)),
            ],
          ),
          const SizedBox(height: 22),
        ],
        RdHeading(i18n.t('skins.outfits.title')),
        const SizedBox(height: 10),
        if (outfits.isEmpty)
          Text(i18n.t('skins.outfits.none'), style: RdText.muted),
        if (texts != null && texts.hasError && !texts.hasValue) ...[
          ToolFailureView(
            i18n: i18n,
            error: texts.error!,
            layout: RdStateLayout.left,
            onRetry: () => retrySkinTexts(ref),
          ),
          const SizedBox(height: 12),
        ],
        for (final (index, outfit) in outfits.indexed) ...[
          if (index > 0) const SizedBox(height: 12),
          RdInset.section(
            key: ValueKey('outfit-${outfit.id}'),
            child: OutfitDetails(
              i18n: i18n,
              outfit: outfit,
              brand: data.brand(outfit.brandId),
              text: texts?.valueOrNull?.texts[outfit.id],
              clock: clock,
              onOpenArt: () => open(outfit),
            ),
          ),
        ],
      ],
    );
  }
}

class _ArtTile extends StatelessWidget {
  const _ArtTile({
    required this.i18n,
    required this.art,
    required this.onOpen,
  });

  static const _width = 100.0;

  final NexusI18n i18n;
  final OperatorArt art;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final label = operatorArtLabel(i18n, art);
    final source = art.unreleasedSource;
    return SizedBox(
      key: ValueKey('art-${art.id}'),
      width: _width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkinPortraitButton(
            art: art,
            width: _width,
            label: '$label, ${i18n.t('skins.openArt')}',
            onPressed: onOpen,
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: RdColors.text,
            ),
          ),
          if (art.artist.isNotEmpty) Text(art.artist, style: RdText.small),
          if (source != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: UnreleasedBadge(
                label: unreleasedLabel(i18n, source),
                tooltip: unreleasedContentDescription(i18n, source),
                small: true,
              ),
            ),
          if (art.dynamicArt)
            Text(
              i18n.t('skins.trait.dynamicArt'),
              style: const TextStyle(fontSize: 12, color: RdColors.accentText),
            ),
        ],
      ),
    );
  }
}
