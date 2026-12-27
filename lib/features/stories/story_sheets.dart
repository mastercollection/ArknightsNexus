import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'stories_controller.dart';
import 'stories_format.dart';
import 'stories_state.dart';

/// A small card of the operator who has the name of a speaker, with a link
/// to its page.
Future<void> showStorySpeaker(
  BuildContext context, {
  required OperatorDetail operator,
  required NexusI18n i18n,
}) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 420,
    barrierLabel: i18n.t('kit.viewer.close'),
    builder: (sheetContext) => RdSheetFrame(
      title: operator.name,
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: RdPortrait(
                  charId: operator.id,
                  name: operator.name,
                  size: 64,
                  radius: RdRadii.inner,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      '★' * operator.rarity,
                      semanticsLabel: '${operator.rarity}★',
                      style: const TextStyle(
                        fontSize: 13,
                        color: RdColors.rarity,
                      ),
                    ),
                    Text(
                      i18n.profession(operator.profession),
                      style: RdText.secondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Text(i18n.t('stories.speaker.note'), style: RdText.muted),
          RdButton(
            key: const Key('story-speaker-open'),
            label: i18n.t('stories.speaker.open'),
            variant: RdButtonVariant.primary,
            onPressed: () {
              Navigator.of(sheetContext).pop();
              context.push(storyOperatorPath(operator.id));
            },
          ),
        ],
      ),
    ),
  );
}

/// The settings of the reader. They hold for every story and are kept with
/// the user's data.
Future<void> showStorySettings(BuildContext context, NexusI18n i18n) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 460,
    barrierLabel: i18n.t('kit.viewer.close'),
    builder: (_) => RdSheetFrame(
      title: i18n.t('stories.settings.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      child: const _Settings(),
    ),
  );
}

class _Settings extends ConsumerStatefulWidget {
  const _Settings();

  @override
  ConsumerState<_Settings> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<_Settings> {
  late final _doctor = TextEditingController(
    text: ref.read(storiesControllerProvider).state.doctorName,
  );

  @override
  void dispose() {
    _doctor.dispose();
    super.dispose();
  }

  static const _labelStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: RdColors.text,
  );

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final stories = ref.watch(storiesControllerProvider);
    final state = stories.state;
    final size = state.fontSize;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 18,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(i18n.t('stories.settings.font'), style: _labelStyle),
            ),
            RdStepButton(
              key: const Key('story-font-smaller'),
              increase: false,
              tooltip: i18n.t('stories.settings.smaller'),
              onPressed: size > StoriesState.minFontSize
                  ? () => stories.setFontSize(size - 1)
                  : null,
            ),
            SizedBox(
              width: 44,
              child: Text(
                '$size',
                key: const Key('story-font-size'),
                textAlign: TextAlign.center,
                style: _labelStyle,
              ),
            ),
            RdStepButton(
              key: const Key('story-font-larger'),
              increase: true,
              tooltip: i18n.t('stories.settings.larger'),
              onPressed: size < StoriesState.maxFontSize
                  ? () => stories.setFontSize(size + 1)
                  : null,
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(i18n.t('stories.settings.doctor'), style: _labelStyle),
            TextField(
              key: const Key('story-doctor-name'),
              controller: _doctor,
              inputFormatters: [
                LengthLimitingTextInputFormatter(StoriesState.maxDoctorName),
              ],
              onChanged: stories.setDoctorName,
              style: RdText.body,
              decoration: InputDecoration(
                hintText: i18n.t('stories.doctor'),
                hintStyle: const TextStyle(color: RdColors.placeholder),
                isDense: true,
                filled: true,
                fillColor: RdColors.field,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                border: const OutlineInputBorder(
                  borderRadius:
                      BorderRadius.all(Radius.circular(RdRadii.control)),
                  borderSide: BorderSide(color: RdColors.border),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius:
                      BorderRadius.all(Radius.circular(RdRadii.control)),
                  borderSide: BorderSide(color: RdColors.border),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius:
                      BorderRadius.all(Radius.circular(RdRadii.control)),
                  borderSide: BorderSide(color: RdColors.accent),
                ),
              ),
            ),
            Text(
              i18n.t(
                'stories.settings.doctorNote',
                {'word': i18n.t('stories.doctor')},
              ),
              style: RdText.small,
            ),
          ],
        ),
        _ScenesSwitch(
          value: state.scenePictures,
          i18n: i18n,
          onChanged: stories.setScenePictures,
        ),
      ],
    );
  }
}

class _ScenesSwitch extends StatelessWidget {
  const _ScenesSwitch({
    required this.value,
    required this.i18n,
    required this.onChanged,
  });

  final bool value;
  final NexusI18n i18n;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          key: const Key('story-scene-pictures'),
          contentPadding: EdgeInsets.zero,
          value: value,
          onChanged: onChanged,
          activeThumbColor: RdColors.onAccent,
          activeTrackColor: RdColors.accent,
          title: Text(
            i18n.t('stories.settings.scenes'),
            style: _SettingsState._labelStyle,
          ),
          subtitle: Text(
            i18n.t('stories.settings.scenesNote'),
            style: RdText.small,
          ),
        ),
      ),
    );
  }
}
