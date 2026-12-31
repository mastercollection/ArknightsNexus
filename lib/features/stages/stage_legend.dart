import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../domain/packs/preview.dart';
import '../../domain/region_reference.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart';
import 'stage_format.dart';
import 'stage_map_geometry.dart';

/// One kind of tile or device of a stage map, with the game's own name and
/// text for it.
@immutable
class StageLegendEntry {
  const StageLegendEntry({
    required this.key,
    required this.isDevice,
    required this.name,
    required this.description,
    required this.positions,
    this.later = false,
    this.listed = true,
    this.source,
  });

  /// The tile key (`tile_gazebo`) or the device id (`trap_001_crate`); a
  /// device that is not there at the start has `#later` after it.
  final String key;
  final bool isDevice;

  /// The game's name; the id when the region's data has none.
  final String name;

  /// The game's text, with its markup; empty when the data has none (the
  /// game describes about one device in four).
  final String description;

  /// Where the map has it, top row first.
  final List<GridPosition> positions;

  /// A device that is not on the map when the battle starts.
  final bool later;

  /// False for the plain tiles (ground, high ground, entrances, ...): the
  /// map's colours tell them apart, so they are neither marked nor listed,
  /// and only a tap on one shows its text.
  final bool listed;

  /// The code of the region ahead the name and the text come from; null for
  /// the reader's own.
  final String? source;
}

/// Tiles every map has and the colours of the map already tell apart.
const _plainTiles = {
  'tile_road',
  'tile_wall',
  'tile_floor',
  'tile_forbidden',
  'tile_start',
  'tile_end',
  'tile_empty',
};

/// The tiles and the pre-placed devices of [detail] the region's data
/// names: the special tiles, one entry per name and text, then the devices
/// by id, then the plain tiles (not [StageLegendEntry.listed]). Tiles the
/// tile table does not know are left out: there is no game text to show
/// for them. A device the region has no name for has that of [ahead].
List<StageLegendEntry> stageLegend(
  StageDetail detail,
  RegionReference reference, {
  PreviewData? ahead,
}) {
  final map = detail.map;
  final tiles = <String, _Building>{};
  final plain = <String, _Building>{};
  for (var row = map.height - 1; row >= 0; row--) {
    for (var col = 0; col < map.width; col++) {
      final position = GridPosition(row: row, col: col);
      final key = map.tileAt(position).tileKey;
      final info = reference.tiles[key];
      if (info == null || info.name.isEmpty) {
        continue;
      }
      // `tile_fence` and `tile_fence_bound` share a name, not a text.
      ((_plainTiles.contains(key)
              ? plain
              : tiles)['${info.name}\n${info.description}'] ??= _Building(
        key: key,
        name: info.name,
        description: info.description,
      ))
          .positions
          .add(position);
    }
  }
  final devices = <String, _Building>{};
  for (final device in detail.devices) {
    final key =
        device.hidden ? '${device.characterKey}#later' : device.characterKey;
    final ownName = reference.traps[device.characterKey];
    final (source, foreign) =
        (ownName == null ? ahead?.device(device.characterKey) : null) ??
            (null, null);
    (devices[key] ??= _Building(
      key: key,
      name: ownName ?? foreign?.name ?? device.characterKey,
      description: reference.trapDescriptions[device.characterKey] ??
          foreign?.description ??
          '',
      later: device.hidden,
      source: source,
    ))
        .positions
        .add(device.position);
  }
  return [
    for (final tile in tiles.values) tile.entry(isDevice: false),
    for (final device in devices.values) device.entry(isDevice: true),
    for (final tile in plain.values) tile.entry(isDevice: false, listed: false),
  ];
}

class _Building {
  _Building({
    required this.key,
    required this.name,
    required this.description,
    this.later = false,
    this.source,
  });

  final String key;
  final String name;
  final String description;
  final bool later;
  final String? source;
  final List<GridPosition> positions = [];

  StageLegendEntry entry({required bool isDevice, bool listed = true}) =>
      StageLegendEntry(
        key: key,
        isDevice: isDevice,
        name: name,
        description: description,
        positions: List.unmodifiable(positions),
        later: later,
        listed: listed,
        source: source,
      );
}

/// A game text with its `<@style>` and `<color=#...>` stretches drawn in
/// colour. The colours are the page's, not the game's: the game writes on a
/// light panel.
TextSpan stageTextSpan(String text, {required TextStyle style}) {
  return TextSpan(
    style: style,
    children: [
      for (final run in stageTextRuns(text))
        TextSpan(text: run.text, style: _runStyle(run)),
    ],
  );
}

TextStyle? _runStyle(StageTextRun run) {
  if (run.color case final argb?) {
    return TextStyle(color: _readable(Color(argb)));
  }
  return switch (run.style) {
    null => null,
    // Conditions of a harder variant.
    'lv.fs' ||
    'lv.mhfs' ||
    'lv.pycfs' ||
    'lv.muitem' =>
      const TextStyle(color: RdColors.danger, fontWeight: FontWeight.w600),
    'lv.sp' =>
      const TextStyle(color: RdColors.warning, fontWeight: FontWeight.w600),
    'lv.ez' =>
      const TextStyle(color: RdColors.accentHover, fontWeight: FontWeight.w600),
    // Names of tiles, devices and mechanics; white in the game too.
    _ => const TextStyle(fontWeight: FontWeight.w700),
  };
}

/// [color] opaque and, when too dark for the page's dark cards (the blue of
/// some event texts), mixed with white.
Color _readable(Color color) {
  final opaque = color.withValues(alpha: 1);
  return opaque.computeLuminance() >= 0.2
      ? opaque
      : Color.lerp(opaque, Colors.white, 0.45)!;
}

/// Marks the special tiles of a map with a corner, and rings the picked
/// ones.
class StageLegendOverlay extends StageMapOverlay {
  const StageLegendOverlay({required this.tiles, required this.picked});

  static const marker = Color(0xFF58C8D8);

  final List<GridPosition> tiles;
  final List<GridPosition> picked;

  @override
  void paint(Canvas canvas, StageMapGeometry geometry) {
    final side = geometry.cell * 0.3;
    final fill = Paint()..color = marker;
    for (final tile in tiles) {
      final rect = geometry.tileRect(tile.row, tile.col);
      canvas.drawPath(
        Path()
          ..moveTo(rect.left, rect.top)
          ..lineTo(rect.left + side, rect.top)
          ..lineTo(rect.left, rect.top + side)
          ..close(),
        fill,
      );
    }
    for (final tile in picked) {
      final rect = RRect.fromRectAndRadius(
        geometry.tileRect(tile.row, tile.col),
        Radius.circular(geometry.cell * 0.08),
      );
      canvas.drawRRect(rect, Paint()..color = const Color(0x2EFFFFFF));
      canvas.drawRRect(
        rect.deflate(1),
        Paint()
          ..color = RdColors.text
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(StageLegendOverlay previous) =>
      !listEquals(previous.tiles, tiles) ||
      !listEquals(previous.picked, picked);
}

/// The square a legend row starts with: a tile with the map's corner mark,
/// or the outline the map draws round a device.
class StageLegendSwatch extends StatelessWidget {
  const StageLegendSwatch({
    required this.isDevice,
    this.marked = true,
    this.size = 14,
    super.key,
  });

  final bool isDevice;

  /// Whether a tile has the corner mark; a plain tile has none.
  final bool marked;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (isDevice) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF2A303B),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: RdColors.warningText, width: 1.5),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _TileSwatchPainter(marked: marked)),
      ),
    );
  }
}

class _TileSwatchPainter extends CustomPainter {
  const _TileSwatchPainter({required this.marked});

  final bool marked;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF454E5E),
    );
    if (!marked) {
      return;
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width * 0.6, 0)
        ..lineTo(0, size.height * 0.6)
        ..close(),
      Paint()..color = StageLegendOverlay.marker,
    );
  }

  @override
  bool shouldRepaint(_TileSwatchPainter oldDelegate) =>
      oldDelegate.marked != marked;
}

/// What a legend entry says: swatch, name, how many, the game's text.
class StageLegendText extends StatelessWidget {
  const StageLegendText({required this.i18n, required this.entry, super.key});

  final NexusI18n i18n;
  final StageLegendEntry entry;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: StageLegendSwatch(
            isDevice: entry.isDevice,
            marked: entry.listed,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    entry.name,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: RdColors.text,
                    ),
                  ),
                  // How many plain tiles a map has says nothing.
                  if (entry.listed) ...[
                    Text(
                      '×${entry.positions.length}',
                      style: RdText.mono(fontSize: 12, color: RdColors.muted),
                    ),
                    RdPill(
                      label: i18n.t(
                        entry.isDevice
                            ? 'stages.legend.device'
                            : 'stages.legend.tile',
                      ),
                    ),
                  ],
                  if (entry.source case final source?)
                    UnreleasedBadge(label: unreleasedLabel(i18n, source)),
                  if (entry.later)
                    RdPill(
                      label: i18n.t('stages.legend.later'),
                      color: RdColors.warningFill,
                      textColor: RdColors.warningText,
                    ),
                ],
              ),
              if (entry.description.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text.rich(
                  stageTextSpan(
                    entry.description,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: RdColors.secondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The special tiles and devices of a map, as rows that pick their tiles on
/// the map. The heading folds the rows away; on phones a long list starts
/// folded, so the stage's numbers under the map card stay within reach.
class StageLegendList extends StatefulWidget {
  const StageLegendList({
    required this.i18n,
    required this.entries,
    required this.picked,
    required this.onPick,
    super.key,
  });

  /// More rows than this start folded on phones.
  static const foldedAbove = 3;

  final NexusI18n i18n;

  /// The listed entries of the map's legend.
  final List<StageLegendEntry> entries;

  /// The keys of the entries whose tiles the map rings.
  final Set<String> picked;
  final ValueChanged<StageLegendEntry> onPick;

  @override
  State<StageLegendList> createState() => _StageLegendListState();
}

class _StageLegendListState extends State<StageLegendList> {
  /// Null until the heading is used: the layout then decides.
  bool? _open;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final entries = widget.entries;
    final picked = widget.picked;
    final open = _open ??
        (context.rdLayout != RdLayout.compact ||
            entries.length <= StageLegendList.foldedAbove);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.control),
            onTap: () => setState(() => _open = !open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: i18n.t('stages.legend.special'),
                        children: [
                          TextSpan(
                            text: '  ${entries.length}',
                            style: RdText.mono(
                              fontSize: 12,
                              color: RdColors.muted,
                            ),
                          ),
                        ],
                      ),
                      style: RdText.small,
                    ),
                  ),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: RdColors.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!open)
          // Folded, the names still say what the map has.
          Text(
            entries.map((entry) => entry.name).toSet().join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: RdText.caption,
          )
        else ...[
          const SizedBox(height: 2),
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Semantics(
                button: true,
                selected: picked.contains(entry.key),
                child: Material(
                  color: picked.contains(entry.key)
                      ? RdColors.accentSoft
                      : RdColors.surface3,
                  borderRadius: BorderRadius.circular(RdRadii.inner),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(RdRadii.inner),
                    onTap: () => widget.onPick(entry),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: StageLegendText(i18n: i18n, entry: entry),
                    ),
                  ),
                ),
              ),
            ),
          Text(i18n.t('stages.legend.hint'), style: RdText.caption),
          if (entries.any(
            (entry) => entry.isDevice && entry.description.trim().isEmpty,
          )) ...[
            const SizedBox(height: 4),
            Text(i18n.t('stages.legend.deviceNote'), style: RdText.caption),
          ],
        ],
      ],
    );
  }
}

/// What the tile picked on the map is, right under the map.
class StageTileInfo extends StatelessWidget {
  const StageTileInfo({
    required this.i18n,
    required this.entries,
    required this.onClose,
    super.key,
  });

  final NexusI18n i18n;
  final List<StageLegendEntry> entries;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return RdInset(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, entry) in entries.indexed) ...[
                    if (index > 0) const SizedBox(height: 10),
                    StageLegendText(i18n: i18n, entry: entry),
                  ],
                ],
              ),
            ),
          ),
          RdIconButton(
            icon: Icons.close,
            tooltip: i18n.t('stages.legend.close'),
            filled: false,
            size: 40,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
