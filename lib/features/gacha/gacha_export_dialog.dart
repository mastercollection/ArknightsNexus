import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/resolved_image_provider.dart';
import '../shared/png_capture.dart';
import 'gacha_providers.dart';
import 'gacha_results.dart';
import 'gacha_tool.dart';
import 'gacha_widgets.dart';

/// Shows the results as the picture they would be saved as.
Future<void> showGachaExportDialog(
  BuildContext context, {
  required GachaView view,
  required GachaPlay play,
}) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 640,
    dialogMaxHeight: 780,
    builder: (_) => _ExportDialog(view: view, play: play),
  );
}

class _ExportDialog extends ConsumerStatefulWidget {
  const _ExportDialog({required this.view, required this.play});

  final GachaView view;
  final GachaPlay play;

  @override
  ConsumerState<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<_ExportDialog> {
  final _picture = GlobalKey();
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  /// Decodes the portraits first: one that is still loading would be a
  /// letter in the picture. A missing one stays a letter.
  Future<void> _load() async {
    final service = ref.read(imageCacheServiceProvider);
    await Future.wait([
      for (final id in GachaResultCard.portraits(widget.play))
        () async {
          try {
            final image = await service.resolve(
              ImageRequest(kind: CachedImageKind.portrait, id: id),
            );
            final provider = resolvedImageProvider(image);
            if (provider != null && mounted) {
              await precacheImage(provider, context, onError: (_, __) {});
            }
          } catch (_) {
            // Shown as its letter.
          }
        }(),
    ]);
    if (mounted) {
      setState(() => _loaded = true);
    }
  }

  Future<void> _save() async {
    final i18n = ref.read(i18nProvider);
    final now = ref.read(gachaClockProvider)();
    setState(() => _saving = true);
    var saved = false;
    Object? failure;
    try {
      final bytes = await capturePng(_picture);
      saved = await ref
          .read(imageExportServiceProvider)
          .savePng(bytes, fileName: gachaExportFileName(now));
    } catch (error) {
      failure = error;
    }
    if (!mounted) {
      return;
    }
    setState(() => _saving = false);
    if (failure != null) {
      showNexusMessage(
        context,
        i18n.t('gacha.export.failed'),
        type: NexusMessageType.error,
      );
    } else if (saved) {
      showNexusMessage(
        context,
        i18n.t('gacha.export.saved'),
        type: NexusMessageType.success,
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    return RdSheetFrame(
      title: i18n.t('gacha.export.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      scrollable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: FittedBox(
                fit: BoxFit.fitWidth,
                child: RepaintBoundary(
                  key: _picture,
                  child: GachaResultCard(
                    view: widget.view,
                    play: widget.play,
                    i18n: i18n,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          RdButton(
            key: const Key('gacha-export-save'),
            label: i18n.t(_loaded ? 'gacha.export.save' : 'gacha.export.wait'),
            icon: Icons.save_alt,
            variant: RdButtonVariant.primary,
            expand: true,
            busy: _saving,
            onPressed: _loaded ? _save : null,
          ),
        ],
      ),
    );
  }
}

/// `headhunting-20261226-2229.png`.
String gachaExportFileName(DateTime now) {
  String two(int value) => value.toString().padLeft(2, '0');
  return 'headhunting-${now.year}${two(now.month)}${two(now.day)}'
      '-${two(now.hour)}${two(now.minute)}.png';
}

/// The picture: the banner, the numbers and everyone of five and six stars.
class GachaResultCard extends StatelessWidget {
  const GachaResultCard({
    required this.view,
    required this.play,
    required this.i18n,
    super.key,
  });

  final GachaView view;
  final GachaPlay play;
  final NexusI18n i18n;

  static const width = 720.0;

  /// Rows of the latest pulls are only drawn for up to ten of them.
  static bool _showsBatch(GachaPlay play) => play.batch.length == 10;

  /// Every operator with a portrait on the card.
  static Set<String> portraits(GachaPlay play) => {
        if (_showsBatch(play))
          for (final pull in play.batch) pull.operatorId,
        ...play.collected(6).keys,
        ...play.collected(5).keys,
      };

  @override
  Widget build(BuildContext context) {
    final setup = play.setup;
    final pool = setup.poolId == null ? null : view.data.pool(setup.poolId!);
    return Container(
      width: width,
      color: RdColors.bg,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            i18n.t(gachaTool.titleKey),
            style: const TextStyle(fontSize: 13, color: RdColors.text3),
          ),
          const SizedBox(height: 4),
          Text(
            pool?.name ?? gachaTypeLabel(i18n, setup.type),
            style: const TextStyle(
              fontSize: 21,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: RdColors.text,
            ),
          ),
          if (pool != null) ...[
            const SizedBox(height: 8),
            GachaPoolTags(pool: pool, i18n: i18n),
          ],
          const SizedBox(height: 16),
          RdCard.tile(
            child: RdAutoGrid(
              columns: 5,
              gap: 8,
              children: gachaStats(i18n, play),
            ),
          ),
          if (_showsBatch(play)) ...[
            _heading(i18n.t('gacha.batch.title', {'count': play.batch.length})),
            _grid([
              for (final pull in play.batch)
                GachaOperatorTile(
                  view: view,
                  operatorId: pull.operatorId,
                  rarity: pull.rarity,
                  caption: gachaPullCaption(i18n, pull),
                  captionColor: gachaPullCaptionColor(pull),
                ),
            ]),
          ],
          for (final rarity in const [6, 5])
            if (play.collected(rarity) case final group
                when group.isNotEmpty) ...[
              _heading(
                '${gachaStars(i18n, rarity)} · '
                '${i18n.t('gacha.collection.group', {
                      'operators': group.length,
                      'copies': play.countOf(rarity),
                    })}',
                color: gachaRarityColor(rarity),
              ),
              _grid([
                for (final MapEntry(key: id, value: copies)
                    in gachaByCopies(group))
                  GachaOperatorTile(
                    view: view,
                    operatorId: id,
                    rarity: rarity,
                    corner: '×$copies',
                  ),
              ]),
            ],
          const SizedBox(height: 16),
          Text(gachaLowCounts(i18n, play.pulls), style: RdText.muted),
          const SizedBox(height: 4),
          Text(i18n.t('gacha.export.note'), style: RdText.caption),
        ],
      ),
    );
  }

  Widget _heading(String text, {Color color = RdColors.text}) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );

  Widget _grid(List<GachaOperatorTile> tiles) => RdAutoGrid(
        minTileWidth: GachaOperatorTile.minWidth,
        columns: 7,
        gap: 8,
        children: tiles,
      );
}
