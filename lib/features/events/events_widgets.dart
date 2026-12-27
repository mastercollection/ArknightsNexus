import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/events.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';
import '../../ui/nexus_media.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../shared/number_format.dart';
import '../skins/skins_tool.dart';
import '../stages/stages_screen.dart';
import '../tools/tool_registry.dart';
import 'events_filter.dart';
import 'events_format.dart';
import 'events_providers.dart';

/// The badge of an event's kind, in the kind's colour.
class EventKindPill extends StatelessWidget {
  const EventKindPill({required this.kind, required this.i18n, super.key});

  final EventKind kind;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final (fill, text) = switch (kind) {
      EventKind.sideStory => (RdColors.accentSoft, RdColors.accentText),
      EventKind.intermezzo => (RdColors.unreleasedFill, RdColors.unreleased),
      EventKind.vignette => (RdColors.successFill, RdColors.success),
      EventKind.mainStory => (RdColors.warningFill, RdColors.warningText),
      EventKind.special => (RdColors.dangerFill, RdColors.dangerText),
      EventKind.signIn || EventKind.other => (
          RdColors.surface3,
          RdColors.text2
        ),
    };
    return RdPill(
      label: eventKindLabel(i18n, kind),
      color: fill,
      textColor: text,
    );
  }
}

/// Where an event is in time: a countdown to its end or to its start, or
/// a mark that its rewards can still be claimed. A mode that stays only says
/// that it runs. Null for an event that is over. [clock] is the pages' clock, so the chip counts from the same time
/// the page compares dates with.
Widget? eventStatusChip(
  EventEntry event,
  NexusI18n i18n,
  DateTime Function() clock,
) {
  final now = EventService.epochSecondsOf(clock());
  switch (eventPeriodOf(event, now)) {
    case EventPeriod.running when event.isPermanent:
      return RdPill(
        label: i18n.t('events.period.running'),
        color: RdColors.successFill,
        textColor: RdColors.success,
      );
    case EventPeriod.running:
      return RdCountdownChip(
        // The end is the last second of the event.
        until: EventService.dateTimeOf(event.endTime + 1),
        i18n: i18n,
        prefix: i18n.t('events.status.endsIn'),
        now: clock,
      );
    case EventPeriod.scheduled:
      return RdCountdownChip(
        until: EventService.dateTimeOf(event.startTime),
        i18n: i18n,
        prefix: i18n.t('events.status.startsIn'),
        endedLabel: i18n.t('events.period.running'),
        now: clock,
      );
    case EventPeriod.ended:
      return event.isClaimableAt(now)
          ? RdPill(
              label: i18n.t('events.status.claimable'),
              color: RdColors.warningFill,
              textColor: RdColors.warningText,
            )
          : null;
  }
}

IconData eventKindIcon(EventKind kind) {
  return switch (kind) {
    EventKind.sideStory => Icons.auto_stories_outlined,
    EventKind.intermezzo => Icons.menu_book_outlined,
    EventKind.vignette => Icons.collections_bookmark_outlined,
    EventKind.mainStory => Icons.flag_outlined,
    EventKind.special => Icons.sports_esports_outlined,
    EventKind.signIn => Icons.event_available_outlined,
    EventKind.other => Icons.task_alt_outlined,
  };
}

/// The icon of an event's currency, else that of its kind, in a square: the
/// picture of a list card, which loads no map preview (250 to 300 KB each).
class EventIcon extends StatelessWidget {
  const EventIcon({required this.event, required this.size, super.key});

  final EventEntry event;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(RdRadii.chip),
      child: Container(
        width: size,
        height: size,
        color: RdColors.surface3,
        child: _eventIcon(event, size),
      ),
    );
  }
}

Widget _eventIcon(EventEntry event, double height) {
  final currency = event.currencies.isEmpty ? null : event.currencies.first;
  return Center(
    child: currency != null
        ? ItemIcon(
            itemId: currency.itemId,
            iconId: currency.iconId,
            name: currency.name,
            size: height - 8,
          )
        : Icon(
            eventKindIcon(event.kind),
            size: height * 0.45,
            color: RdColors.text3,
          ),
  );
}

/// A tutorial stage (`OS-TR-1`, `TR-3`).
final _tutorialCode = RegExp(r'(^|-)TR-');

/// The picture of an event's page: the map of its first battle that is not a
/// tutorial, else what [EventIcon] shows. The game data has no banners.
class EventArt extends StatelessWidget {
  const EventArt({
    required this.event,
    required this.width,
    super.key,
  });

  final EventEntry event;
  final double width;

  /// Map previews are 512 x 286.
  double get height => (width * 286 / 512).roundToDouble();

  String? get _stageId {
    String? tutorial;
    for (final zone in event.zones) {
      for (final stage in zone.stages) {
        if (stage.isStory) {
          continue;
        }
        if (!_tutorialCode.hasMatch(stage.code)) {
          return stage.stageId;
        }
        tutorial ??= stage.stageId;
      }
    }
    return tutorial;
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.chip);
    final fallback = _eventIcon(event, height);
    final stageId = _stageId;
    return ClipRRect(
      borderRadius: radius,
      child: Container(
        width: width,
        height: height,
        color: RdColors.surface3,
        child: stageId == null
            ? fallback
            : CachedImage(
                kind: CachedImageKind.mapPreview,
                id: stageId,
                width: width,
                height: height,
                shape: BoxShape.rectangle,
                placeholder: fallback,
              ),
      ),
    );
  }
}

/// A small rounded box that opens [target] when it has one.
class EventLinkBox extends StatelessWidget {
  const EventLinkBox({
    required this.child,
    this.target,
    this.semanticLabel,
    this.onOpen,
    super.key,
  });

  final Widget child;

  /// A location to push; null draws a plain box.
  final String? target;
  final String? semanticLabel;

  /// Opens the target instead of a push. A box in a sheet needs it: a page
  /// pushed from there would open below the sheet.
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final target = this.target;
    final onOpen = this.onOpen;
    final radius = BorderRadius.circular(RdRadii.control);
    return Semantics(
      button: target != null,
      label: target == null ? null : semanticLabel,
      child: RdTapTarget(
        child: Material(
          color: RdColors.surface3,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: target == null
                ? null
                : () => onOpen == null ? context.push(target) : onOpen(target),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// An operator an event gives: portrait and name, opening the operator's
/// page when the region's data has the operator, and for an outfit the
/// operator's outfits.
class EventOperatorChip extends ConsumerWidget {
  const EventOperatorChip({
    required this.operatorId,
    required this.name,
    required this.i18n,
    this.isOutfit = false,
    this.linked = false,
    this.dense = false,
    super.key,
  });

  final String operatorId;
  final String name;
  final NexusI18n i18n;

  /// The reward is an outfit of the operator.
  final bool isOutfit;
  final bool linked;

  /// The size used on a list card.
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outfits = isOutfit &&
        ref
            .watch(nexusToolsProvider)
            .any((tool) => tool.id == skinsTool.id && tool.available);
    final size = dense ? 22.0 : 36.0;
    final label =
        isOutfit ? i18n.t('events.reward.outfit', {'name': name}) : name;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RdPortrait(
          charId: operatorId,
          name: name,
          size: size,
          radius: dense ? 6 : 8,
        ),
        SizedBox(width: dense ? 6 : 10),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: dense ? 12 : 13,
              color: linked && !dense ? RdColors.link : RdColors.text2,
            ),
          ),
        ),
      ],
    );
    if (dense) {
      return row;
    }
    return EventLinkBox(
      target: !linked
          ? null
          : outfits
              ? skinsOperatorPath(operatorId)
              : '/operators/${Uri.encodeComponent(operatorId)}',
      semanticLabel: i18n.t('events.open', {'name': name}),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
        child: row,
      ),
    );
  }
}

/// The name of a reward: the region's own item or operator name, else the
/// name the pack carries, else what kind of thing it is, else its id.
String eventRewardName(
  NexusI18n i18n,
  EventReward reward,
  EventsLookup lookup, {
  Map<String, String> names = const {},
}) {
  final item = lookup.items[reward.id]?.name;
  if (item != null && item.isNotEmpty) {
    return item;
  }
  final name =
      reward.name ?? names[reward.id] ?? lookup.operators[reward.id]?.name;
  switch (reward.type) {
    case 'CHAR_SKIN':
      final skinOf = name ?? lookup.operators[_operatorOfSkin(reward.id)]?.name;
      return skinOf == null
          ? i18n.t('events.reward.type.outfit')
          : i18n.t('events.reward.outfit', {'name': skinOf});
    case 'PLAYER_AVATAR':
      return name ?? i18n.t('events.reward.type.avatar');
    case 'FURN':
      return name ?? i18n.t('events.reward.type.furniture');
    case 'CHARM':
      return name ?? i18n.t('events.reward.type.charm');
  }
  return name ?? reward.id;
}

String _operatorOfSkin(String skinId) {
  final at = skinId.indexOf('@');
  return at < 0 ? skinId : skinId.substring(0, at);
}

/// One reward: icon, name and count. Opens the item's or the operator's
/// page when the region's data has it.
class EventRewardChip extends StatelessWidget {
  const EventRewardChip({
    required this.reward,
    required this.lookup,
    required this.i18n,
    this.names = const {},
    this.caption,
    this.dense = false,
    this.onOpen,
    super.key,
  });

  final EventReward reward;
  final EventsLookup lookup;
  final NexusI18n i18n;

  /// Names by id, from the mission pack.
  final Map<String, String> names;

  /// A second line under the name.
  final String? caption;

  /// The size used in long lists (missions).
  final bool dense;

  /// See [EventLinkBox.onOpen].
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final item = lookup.items[reward.id];
    final isSkin = reward.type == 'CHAR_SKIN';
    final operatorId = isSkin
        ? _operatorOfSkin(reward.id)
        : (reward.type == 'CHAR' || lookup.operators.containsKey(reward.id))
            ? reward.id
            : null;
    final name = eventRewardName(i18n, reward, lookup, names: names);
    final size = dense ? 24.0 : 32.0;
    final String? target;
    final Widget icon;
    if (item != null) {
      target = '/items/${Uri.encodeComponent(reward.id)}';
      icon = ItemIcon(
        itemId: reward.id,
        iconId: item.iconId,
        name: name,
        size: size,
      );
    } else if (operatorId != null && reward.type != 'FURN') {
      target = lookup.operators.containsKey(operatorId)
          ? '/operators/${Uri.encodeComponent(operatorId)}'
          : null;
      icon = RdPortrait(
        charId: operatorId,
        name: name,
        size: size,
        radius: dense ? 6 : 8,
      );
    } else {
      target = null;
      icon = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: RdColors.white5,
          borderRadius: BorderRadius.circular(dense ? 6 : 8),
        ),
        child: Icon(
          switch (reward.type) {
            'FURN' => Icons.chair_outlined,
            'PLAYER_AVATAR' => Icons.account_circle_outlined,
            _ => Icons.card_giftcard_outlined,
          },
          size: dense ? 15 : 18,
          color: RdColors.text3,
        ),
      );
    }
    final count =
        reward.count > 1 ? ' ×${formatWholeNumber(reward.count)}' : '';
    final caption = this.caption;
    return EventLinkBox(
      target: target,
      semanticLabel: i18n.t('events.open', {'name': name}),
      onOpen: onOpen,
      child: Padding(
        padding: dense
            ? const EdgeInsets.fromLTRB(5, 5, 10, 5)
            : const EdgeInsets.fromLTRB(6, 6, 12, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      text: name,
                      children: [
                        if (count.isNotEmpty)
                          TextSpan(
                            text: count,
                            style: const TextStyle(color: RdColors.text2),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: dense ? 12 : 13,
                      color: target == null ? RdColors.text : RdColors.link,
                    ),
                  ),
                  if (caption != null) ...[
                    const SizedBox(height: 2),
                    Text(caption, style: RdText.small),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An item of the region by id (a currency, a dropped material): icon and
/// name, opening the item's page when the region's data has the item.
class EventItemChip extends StatelessWidget {
  const EventItemChip({
    required this.itemId,
    required this.lookup,
    required this.i18n,
    this.name,
    this.iconId,
    super.key,
  });

  final String itemId;
  final EventsLookup lookup;
  final NexusI18n i18n;

  /// The pack's name and icon, for an item the snapshot lacks.
  final String? name;
  final String? iconId;

  @override
  Widget build(BuildContext context) {
    final item = lookup.items[itemId];
    final name = item?.name ?? this.name ?? itemId;
    return EventLinkBox(
      target: item == null ? null : '/items/${Uri.encodeComponent(itemId)}',
      semanticLabel: i18n.t('events.open', {'name': name}),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ItemIcon(
              itemId: itemId,
              iconId: iconId ?? item?.iconId,
              name: name,
              size: 32,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: item == null ? RdColors.text : RdColors.link,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The code of [stage]; for one without (the maps of Stronghold Protocol) the
/// end of its id: `act3autochess_m01` is `M01`.
String eventStageLabel(EventStage stage) => stage.code.isNotEmpty
    ? stage.code
    : stage.stageId.substring(stage.stageId.indexOf('_') + 1).toUpperCase();

/// A stage of an event: its code, opening the stage's page when the region's
/// data has the stage.
class EventStageTile extends StatelessWidget {
  const EventStageTile({
    required this.stage,
    required this.i18n,
    this.linked = false,
    this.cost,
    this.note,
    super.key,
  });

  final EventStage stage;
  final NexusI18n i18n;
  final bool linked;

  /// The sanity one run costs, after the code; null shows none.
  final int? cost;

  /// At the end: when the stage opened, when later than its zone.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final cost = this.cost;
    final note = this.note;
    return EventLinkBox(
      target: linked ? StagesScreen.detailPath(stage.stageId) : null,
      semanticLabel: i18n.t('events.open', {'name': eventStageLabel(stage)}),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40, minWidth: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (stage.isStory) ...[
                Tooltip(
                  message: i18n.t('events.detail.stage.story'),
                  child: const Icon(
                    Icons.menu_book_outlined,
                    size: 14,
                    color: RdColors.text3,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                eventStageLabel(stage),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: linked ? RdColors.link : RdColors.text2,
                ),
              ),
              if (cost != null) ...[
                const SizedBox(width: 6),
                Text(i18n.t('stages.ap', {'ap': cost}), style: RdText.small),
              ],
              if (note != null) ...[
                const SizedBox(width: 6),
                Text(note, style: RdText.small),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A titled card of an event's page.
class EventSection extends StatelessWidget {
  const EventSection({
    required this.title,
    required this.child,
    this.trailing,
    this.note,
    super.key,
  });

  final String title;
  final Widget child;

  /// At the end of the title row (a count).
  final Widget? trailing;

  /// A line under the title: where the data comes from, what is estimated.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    final note = this.note;
    return RdCard(
      padding: EdgeInsets.all(context.rdLayout == RdLayout.compact ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: RdHeading(title)),
              if (trailing != null) trailing,
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note, style: RdText.small),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
