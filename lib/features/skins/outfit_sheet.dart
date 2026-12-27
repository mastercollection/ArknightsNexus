import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/app_prefs.dart';
import '../skin_planner/skin_planner_tool.dart';
import '../tools/tool_registry.dart';
import 'operator_outfits.dart';
import 'outfit_widgets.dart';
import 'skins_providers.dart';
import 'skins_tool.dart';

/// The details of one outfit over the gallery. [plannerLink] false leaves out
/// the link to the outfit planner, for the planner itself.
Future<void> showOutfitSheet(
  BuildContext context,
  Outfit outfit, {
  bool plannerLink = true,
}) {
  // The sheet's own context goes with it; its links open from the page's.
  final router = GoRouter.of(context);
  return showRdSheet<void>(
    context: context,
    maxWidth: 720,
    builder: (context) => _OutfitSheet(
      outfit: outfit,
      router: router,
      plannerLink: plannerLink,
    ),
  );
}

class _OutfitSheet extends ConsumerWidget {
  const _OutfitSheet({
    required this.outfit,
    required this.router,
    required this.plannerLink,
  });

  /// As the gallery had it.
  final Outfit outfit;
  final GoRouter router;
  final bool plannerLink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final data = ref.watch(skinsDataProvider).valueOrNull;
    // In the words of the region selected now.
    final outfit = data?.outfit(this.outfit.id) ?? this.outfit;
    final operators = ref.watch(skinOperatorsProvider).valueOrNull;
    final texts = ref.watch(skinTextsProvider);
    final operator = operators?[outfit.operatorId];
    final operatorName = operator?.name ?? outfit.operatorId;
    // The planner is about what the store sells.
    final planned = plannerLink &&
        outfit.sales.isNotEmpty &&
        ref
            .watch(nexusToolsProvider)
            .any((tool) => tool.id == skinPlannerTool.id && tool.available);

    void openArt() {
      final (:arts, :outfits) = data == null
          ? (arts: const <OperatorArt>[], outfits: [outfit])
          : operatorSkinArts(
              data,
              outfit.operatorId,
              includeUnreleased:
                  outfit.isUnreleased || ref.read(includeUnreleasedProvider),
            );
      final all = <SkinArt>[...arts, ...outfits];
      showSkinArts(
        context,
        i18n: i18n,
        operatorName: operatorName,
        arts: all,
        index: all.indexWhere((art) => art.id == outfit.id),
      );
    }

    void leaveFor(String location) {
      Navigator.of(context).pop();
      router.push(location);
    }

    return RdSheetFrame(
      closeLabel: i18n.t('kit.viewer.close'),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RdHeading(outfit.name, fontSize: 17),
          const SizedBox(height: 2),
          Text(operatorName, style: RdText.muted),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          OutfitDetails(
            i18n: i18n,
            outfit: outfit,
            brand: data?.brand(outfit.brandId),
            text: texts.valueOrNull?.texts[outfit.id],
            clock: ref.watch(skinsClockProvider),
            showName: false,
            onOpenArt: openArt,
          ),
          if (texts.hasError && !texts.hasValue) ...[
            const SizedBox(height: 14),
            ToolFailureView(
              i18n: i18n,
              error: texts.error!,
              layout: RdStateLayout.left,
              onRetry: () => retrySkinTexts(ref),
            ),
          ],
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RdButton(
                label: i18n.t('skins.openArt'),
                icon: Icons.zoom_out_map,
                variant: RdButtonVariant.primary,
                onPressed: openArt,
              ),
              if (planned)
                RdButton(
                  key: const Key('outfit-planner'),
                  label: i18n.t('skins.openPlanner'),
                  icon: skinPlannerTool.icon,
                  onPressed: () => leaveFor(skinPlannerOutfitPath(outfit.id)),
                ),
              RdButton(
                label: i18n.t('skins.openAll'),
                icon: Icons.photo_library_outlined,
                onPressed: () => leaveFor(skinsOperatorPath(outfit.operatorId)),
              ),
              if (operator != null)
                RdButton(
                  label: i18n.t('skins.openOperator'),
                  icon: Icons.person_outline,
                  onPressed: () => leaveFor('/operators/${outfit.operatorId}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
