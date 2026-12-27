import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/share_code.dart';
import '../../services/sim/sim_board.dart';
import '../../services/sim/sim_drawing.dart';
import '../../services/sim/sim_layout.dart';
import '../../services/sim/sim_saved_layouts.dart';
import '../../ui/nexus_overlays.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../settings/settings_dialogs.dart';
import 'sim_controller.dart';
import 'sim_dialogs.dart';
import 'sim_layouts.dart';
import 'sim_menu.dart';
import 'sim_tool.dart';

/// Opens the saved layouts, with a field for a layout of others, and with
/// [current] the ways to save and to share the board that is open. What the
/// user picks opens as a preview; a layout taken from there opens the
/// simulator on its stage, unless that is [openStageId]. Completes with true
/// when the board of [openStageId] was replaced.
Future<bool> openSimLayouts(
  BuildContext context, {
  SimLayout? current,
  String? openStageId,
}) async {
  final code = await showRdSheet<String>(
    context: context,
    maxWidth: 560,
    dialogMaxHeight: 720,
    builder: (_) => SimLayoutsSheet(current: current),
  );
  if (code == null || !context.mounted) {
    return false;
  }
  final stageId = await context.push<String>(simLayoutPath(code));
  if (stageId == null || !context.mounted) {
    return false;
  }
  if (stageId == openStageId) {
    return true;
  }
  unawaited(context.push(simPath(stageId)));
  return false;
}

/// `1-7 The Tyrant`, or `1-7 The Tyrant 2` when there is a layout of that
/// name.
String freeSimLayoutName(StageSummary stage, SimLayoutsState layouts) {
  final name = simOneLine(
    '${stage.code} ${stage.name}',
    // Room for the number.
    simMaxLayoutName - 3,
  );
  var free = name;
  for (var i = 2; layouts.has(free); i++) {
    free = '$name $i';
  }
  return free;
}

/// `2 operators deployed`, and the summons behind it when there are any.
String simUnitCounts(NexusI18n i18n, List<SimPlacement> placements) {
  final summons = placements.where((p) => p.tokenId != null).length;
  return [
    i18n.t('sim.layouts.units', {'count': placements.length - summons}),
    if (summons > 0) i18n.t('sim.layouts.summons', {'count': summons}),
  ].join(', ');
}

String simShareErrorText(NexusI18n i18n, ShareCodeError error) =>
    i18n.t('sim.share.error.${error.name}');

/// Completes with the code of the layout to open.
class SimLayoutsSheet extends ConsumerStatefulWidget {
  const SimLayoutsSheet({this.current, super.key});

  /// The board that is open; null on the list of stages.
  final SimLayout? current;

  @override
  ConsumerState<SimLayoutsSheet> createState() => _SimLayoutsSheetState();
}

class _SimLayoutsSheetState extends ConsumerState<SimLayoutsSheet> {
  final _name = TextEditingController();
  final _paste = TextEditingController();
  String? _saveError;
  ShareCodeError? _pasteError;
  final _pasteErrorKey = GlobalKey();
  bool _busy = false;

  /// Whether [_name] has got the name it begins with.
  bool _named = false;

  /// The code of the open board; null when it is empty.
  late final String? _code = switch (widget.current) {
    final current?
        when current.squad.all.isNotEmpty || current.drawings.isNotEmpty =>
      current.encode(),
    _ => null,
  };

  @override
  void dispose() {
    _name.dispose();
    _paste.dispose();
    super.dispose();
  }

  Future<void> _save(String code) async {
    final name = simOneLine(_name.text, simMaxLayoutName);
    if (_busy || name.isEmpty) {
      return;
    }
    final i18n = ref.read(i18nProvider);
    setState(() => _busy = true);
    final result = await ref.read(simLayoutsProvider.notifier).save(name, code);
    if (!mounted) {
      return;
    }
    final problem = simLayoutsProblem(i18n, result);
    setState(() {
      _busy = false;
      _saveError = problem;
    });
    if (problem == null) {
      FocusScope.of(context).unfocus();
      showNexusMessage(
        context,
        i18n.t('sim.layouts.saved', {'name': name}),
        type: NexusMessageType.success,
      );
    }
  }

  void _openPasted() {
    if (_paste.text.trim().isEmpty) {
      return;
    }
    final code = findSimLayoutCode(_paste.text);
    try {
      if (code == null) {
        throw const ShareCodeException(ShareCodeError.malformed);
      }
      SimLayout.decode(code);
    } on ShareCodeException catch (exception) {
      setState(() => _pasteError = exception.error);
      // The field is the last thing in the sheet: the message is below it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final error = _pasteErrorKey.currentContext;
        if (error != null) {
          unawaited(
            Scrollable.ensureVisible(
              error,
              alignment: 1,
              duration: const Duration(milliseconds: 200),
            ),
          );
        }
      });
      return;
    }
    Navigator.of(context).pop(code);
  }

  void _rename(NexusI18n i18n, SimSavedLayout layout) => unawaited(
        showSimTextDialog(
          context,
          i18n: i18n,
          title: i18n.t('sim.layouts.rename'),
          hint: i18n.t('sim.layouts.name'),
          confirm: i18n.t('sim.layouts.rename.confirm'),
          maxLength: simMaxLayoutName,
          initial: layout.name,
          onSubmit: (name) async => simLayoutsProblem(
            i18n,
            await ref
                .read(simLayoutsProvider.notifier)
                .rename(layout.name, name),
          ),
        ),
      );

  Future<void> _delete(NexusI18n i18n, SimSavedLayout layout) async {
    final confirmed = await showSettingsConfirm(
      context: context,
      title: i18n.t('sim.layouts.delete.title'),
      message: i18n.t('sim.layouts.delete.message', {'name': layout.name}),
      confirmText: i18n.t('sim.delete'),
      cancelText: i18n.t('sim.cancel'),
    );
    if (!confirmed || !mounted) {
      return;
    }
    final result =
        await ref.read(simLayoutsProvider.notifier).delete(layout.name);
    if (simLayoutsProblem(i18n, result) case final problem? when mounted) {
      showNexusMessage(context, problem, type: NexusMessageType.error);
    }
  }

  void _copyLink(NexusI18n i18n, String code) => unawaited(
        copySimText(
          context,
          i18n,
          '${simLayoutLink(code)}',
          done: i18n.t('sim.share.linkCopied'),
        ),
      );

  void _copyCode(NexusI18n i18n, String code) => unawaited(
        copySimText(
          context,
          i18n,
          code,
          done: i18n.t('sim.share.codeCopied'),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final saved = ref.watch(simLayoutsProvider);
    final stages = {
      for (final stage
          in ref.watch(simStagesProvider).valueOrNull ?? const <StageSummary>[])
        stage.stageId: stage,
    };
    final height = RdSheetFrame.isSheet(context) ? 48.0 : 40.0;
    const gap = SizedBox(height: 22);

    return RdSheetFrame(
      title: i18n.t('sim.layouts'),
      closeLabel: i18n.t('sim.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.current case final current?) ...[
            ..._current(
              i18n,
              saved,
              stages[current.stageId],
              height: height,
            ),
            gap,
          ],
          ..._list(i18n, saved, stages),
          gap,
          ..._others(i18n, height: height),
        ],
      ),
    );
  }

  List<Widget> _current(
    NexusI18n i18n,
    SimLayoutsState saved,
    StageSummary? stage, {
    required double height,
  }) {
    final code = _code;
    if (code == null) {
      return [
        RdHeading(i18n.t('sim.layouts.current')),
        const SizedBox(height: 10),
        RdNotice(text: i18n.t('sim.layouts.nothing')),
      ];
    }
    if (!_named && saved.loaded && stage != null) {
      _named = true;
      _name.text = freeSimLayoutName(stage, saved);
    }
    return [
      RdHeading(i18n.t('sim.layouts.current')),
      const SizedBox(height: 10),
      SimTextField(
        key: const Key('sim-layout-name'),
        controller: _name,
        hint: i18n.t('sim.layouts.name'),
        label: i18n.t('sim.layouts.name'),
        height: height,
        maxLength: simMaxLayoutName,
        onChanged: (_) => setState(() => _saveError = null),
        onSubmitted: (_) => unawaited(_save(code)),
      ),
      const SizedBox(height: 8),
      ValueListenableBuilder(
        valueListenable: _name,
        builder: (_, value, __) {
          final name = simOneLine(value.text, simMaxLayoutName);
          final replaces = saved.has(name);
          return RdButton(
            key: const Key('sim-layout-save'),
            label: i18n.t(
              replaces ? 'sim.layouts.replace' : 'sim.layouts.save',
            ),
            icon: Icons.save_outlined,
            variant: RdButtonVariant.primary,
            height: height,
            expand: true,
            busy: _busy,
            onPressed: name.isEmpty || !saved.loaded
                ? null
                : () => unawaited(_save(code)),
          );
        },
      ),
      if (_saveError case final error?) ...[
        const SizedBox(height: 10),
        RdNotice(
          key: const Key('sim-layout-error'),
          text: error,
          tone: RdNoticeTone.danger,
        ),
      ],
      const SizedBox(height: 8),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: RdButton(
              key: const Key('sim-copy-link'),
              label: i18n.t('sim.share.copyLink'),
              icon: Icons.link,
              variant: RdButtonVariant.tonal,
              height: height,
              expand: true,
              onPressed: () => _copyLink(i18n, code),
            ),
          ),
          Expanded(
            child: RdButton(
              key: const Key('sim-copy-code'),
              label: i18n.t('sim.share.copyCode'),
              icon: Icons.copy,
              height: height,
              expand: true,
              onPressed: () => _copyCode(i18n, code),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(i18n.t('sim.share.note'), style: RdText.small),
    ];
  }

  List<Widget> _list(
    NexusI18n i18n,
    SimLayoutsState saved,
    Map<String, StageSummary> stages,
  ) =>
      [
        Row(
          children: [
            Expanded(child: RdHeading(i18n.t('sim.layouts.saved.title'))),
            Text(
              '${saved.layouts.length}/$simMaxLayouts',
              style: RdText.mono(fontSize: 13, color: RdColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!saved.loaded)
          RdToolLoading(i18n: i18n, layout: RdStateLayout.left)
        else if (saved.layouts.isEmpty)
          Text(i18n.t('sim.layouts.empty'), style: RdText.muted)
        else
          for (final layout in saved.layouts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _LayoutRow(
                key: ValueKey('sim-layout-${layout.name}'),
                i18n: i18n,
                layout: layout,
                stages: stages,
                onOpen: () => Navigator.of(context).pop(layout.code),
                menu: [
                  SimMenuItem(
                    name: 'link',
                    icon: Icons.link,
                    label: i18n.t('sim.share.copyLink'),
                    onPressed: () => _copyLink(i18n, layout.code),
                  ),
                  SimMenuItem(
                    name: 'code',
                    icon: Icons.copy,
                    label: i18n.t('sim.share.copyCode'),
                    onPressed: () => _copyCode(i18n, layout.code),
                  ),
                  SimMenuItem(
                    name: 'rename',
                    icon: Icons.edit_outlined,
                    label: i18n.t('sim.layouts.rename'),
                    onPressed: () => _rename(i18n, layout),
                  ),
                  SimMenuItem(
                    name: 'delete',
                    icon: Icons.delete_outline,
                    label: i18n.t('sim.delete'),
                    danger: true,
                    onPressed: () => unawaited(_delete(i18n, layout)),
                  ),
                ],
              ),
            ),
      ];

  /// The Android app opens no web links, so a link gets into it here.
  List<Widget> _others(NexusI18n i18n, {required double height}) => [
        RdHeading(
          i18n.t('sim.share.open'),
          description: i18n.t('sim.share.open.hint'),
          descriptionStyle: RdText.small,
        ),
        const SizedBox(height: 10),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: SimTextField(
                key: const Key('sim-paste'),
                controller: _paste,
                hint: i18n.t('sim.share.field'),
                label: i18n.t('sim.share.open'),
                height: height,
                onChanged: (_) => setState(() => _pasteError = null),
                onSubmitted: (_) => _openPasted(),
              ),
            ),
            RdButton(
              key: const Key('sim-paste-open'),
              label: i18n.t('sim.share.view'),
              height: height,
              onPressed: _openPasted,
            ),
          ],
        ),
        if (_pasteError case final error?) ...[
          const SizedBox(height: 10),
          KeyedSubtree(
            key: _pasteErrorKey,
            child: RdNotice(
              key: const Key('sim-paste-error'),
              text: simShareErrorText(i18n, error),
              tone: RdNoticeTone.danger,
            ),
          ),
        ],
      ];
}

/// A saved layout: its name, the stage and what is on the map.
class _LayoutRow extends StatelessWidget {
  const _LayoutRow({
    required this.i18n,
    required this.layout,
    required this.stages,
    required this.onOpen,
    required this.menu,
    super.key,
  });

  final NexusI18n i18n;
  final SimSavedLayout layout;
  final Map<String, StageSummary> stages;
  final VoidCallback onOpen;
  final List<SimMenuItem> menu;

  /// The stage and the counts, or why the layout cannot be read.
  (String, bool) _content() {
    try {
      final content = SimLayout.decode(layout.code);
      final stage = stages[content.stageId];
      return (
        [
          stage == null ? content.stageId : '${stage.code} ${stage.name}',
          simUnitCounts(i18n, content.placements),
          if (content.drawings.isNotEmpty)
            i18n.t(
              'sim.layouts.drawings',
              {'count': content.drawings.length},
            ),
        ].join(' · '),
        true,
      );
    } on ShareCodeException catch (exception) {
      return (simShareErrorText(i18n, exception.error), false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (text, readable) = _content();
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.control),
      side: const BorderSide(color: RdColors.hairline),
    );
    return Material(
      color: RdColors.surface3,
      shape: shape,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              enabled: readable,
              child: InkWell(
                customBorder: shape,
                onTap: readable ? onOpen : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        layout.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RdText.sectionTitle,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: RdText.small.copyWith(
                          color:
                              readable ? RdColors.text2 : RdColors.warningText,
                        ),
                      ),
                      if (layout.savedAt > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          formatEventDateTime(layout.savedAt),
                          style: RdText.mono(
                            fontSize: 11,
                            color: RdColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          SimMenuButton(
            key: ValueKey('sim-layout-menu-${layout.name}'),
            tooltip: i18n.t('sim.more'),
            filled: false,
            items: menu,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}
