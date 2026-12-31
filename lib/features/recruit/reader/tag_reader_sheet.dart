import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/recruit_data.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/recruit_engine.dart';
import '../../../services/recruit_text_matcher.dart';
import '../../../services/text_recognizer.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_snapshot_providers.dart';
import '../recruit_providers.dart';

/// Asks for a picture file and gives its bytes; null when the user picked
/// none. Throws when the file cannot be read.
final tagPictureFileProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'bmp', 'webp'],
      withData: true,
      lockParentWindow: true,
    );
    return result?.files.singleOrNull?.bytes;
  },
);

/// Reads recruitment tags from a picture and proposes them. Nothing changes
/// in the calculator before the user takes the proposal over.
Future<void> showTagReaderSheet(BuildContext context) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 560,
    dialogMaxHeight: 720,
    builder: (sheetContext) => Consumer(
      builder: (context, ref, _) {
        final i18n = ref.watch(i18nProvider);
        final recognizer = ref.watch(textRecognizerProvider);
        final data = ref.watch(recruitDataProvider).valueOrNull;
        return RdSheetFrame(
          title: i18n.t('recruit_reader.title'),
          closeLabel: i18n.t('kit.viewer.close'),
          child: recognizer == null || data == null || !data.isUsable
              ? RdToolLoading(i18n: i18n, layout: RdStateLayout.left)
              : _Reader(recognizer: recognizer, tags: data.tags, i18n: i18n),
        );
      },
    ),
  );
}

/// What came of the last picture.
sealed class _Outcome {
  const _Outcome();
}

class _Found extends _Outcome {
  const _Found(this.picture, this.readings);

  final Uint8List picture;
  final List<RecruitTagReading> readings;
}

/// Nothing to propose: a note under [key], as an error when [failed].
class _Note extends _Outcome {
  const _Note(this.key, {this.failed = false, this.picture});

  final String key;
  final bool failed;
  final Uint8List? picture;
}

class _Reader extends ConsumerStatefulWidget {
  const _Reader({
    required this.recognizer,
    required this.tags,
    required this.i18n,
  });

  final TextRecognizer recognizer;
  final List<RecruitTag> tags;
  final NexusI18n i18n;

  @override
  ConsumerState<_Reader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<_Reader> {
  /// The language the region's tags are read in; null while it is looked up
  /// and where Windows cannot read it.
  String? _language;
  bool _languageKnown = false;

  bool _busy = false;
  _Outcome? _outcome;

  /// The proposed tags the user leaves in.
  final _marked = <int>{};

  @override
  void initState() {
    super.initState();
    unawaited(_findLanguage());
  }

  Future<void> _findLanguage() async {
    String? language;
    _Outcome? outcome;
    try {
      language = recognizerLanguageOf(
        ref.read(regionProvider),
        await widget.recognizer.languages(),
      );
    } on TextRecognizerException {
      outcome = const _Note('recruit_reader.failed', failed: true);
    }
    if (mounted) {
      setState(() {
        _language = language;
        _languageKnown = outcome == null;
        _outcome = outcome;
      });
    }
  }

  /// Reads the picture [load] gives; [none] is the note when it gives none.
  Future<void> _read(Future<Uint8List?> Function() load, {String? none}) async {
    final language = _language;
    if (_busy || language == null) {
      return;
    }
    setState(() => _busy = true);
    var outcome = _outcome;
    try {
      final picture = await load();
      if (picture == null) {
        outcome = none == null ? outcome : _Note(none);
      } else {
        final readings = matchRecognizedTags(
          await widget.recognizer.read(picture, language),
          widget.tags,
        );
        outcome = readings.isEmpty
            ? _Note('recruit_reader.none', picture: picture)
            : _Found(picture, readings);
      }
    } on TextRecognizerException catch (error) {
      outcome = _Note(
        switch (error.problem) {
          TextRecognizerProblem.image => 'recruit_reader.badPicture',
          TextRecognizerProblem.clipboard => 'recruit_reader.clipboardBusy',
          _ => 'recruit_reader.failed',
        },
        failed: true,
      );
    } on Exception {
      // The picked file: in use, moved away or not downloaded.
      outcome = const _Note('recruit_reader.noAccess', failed: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _show(outcome);
        });
      }
    }
  }

  void _show(_Outcome? outcome) {
    if (identical(outcome, _outcome)) {
      return;
    }
    _outcome = outcome;
    _marked.clear();
    if (outcome is _Found) {
      _marked.addAll(_proposal(outcome.readings));
    }
  }

  /// The tags marked at first: all of them, or when the picture shows more
  /// than a recruitment has, those read exactly before the uncertain ones.
  static Iterable<int> _proposal(List<RecruitTagReading> readings) {
    return [
      ...readings.where((reading) => reading.isExact),
      ...readings.where((reading) => !reading.isExact),
    ].take(recruitTagLimit).map((reading) => reading.tagId);
  }

  void _pick() => unawaited(_read(ref.read(tagPictureFileProvider)));

  void _paste() => unawaited(
        _read(
          widget.recognizer.clipboardImage,
          none: 'recruit_reader.clipboardEmpty',
        ),
      );

  void _toggle(int tagId) {
    setState(() {
      if (!_marked.remove(tagId) && _marked.length < recruitTagLimit) {
        _marked.add(tagId);
      }
    });
  }

  void _use(_Found found) {
    ref.read(recruitSelectionProvider.notifier).replace([
      for (final reading in found.readings)
        if (_marked.contains(reading.tagId)) reading.tagId,
    ]);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final outcome = _outcome;
    if (_languageKnown && _language == null) {
      return RdStatePanel(
        key: const Key('tag-reader-language'),
        kind: RdStateKind.empty,
        layout: RdStateLayout.left,
        surface: RdStateSurface.inner,
        title: i18n.t('recruit_reader.language.title'),
        message: i18n.t('recruit_reader.language.message'),
        action: RdButton(
          label: i18n.t('recruit_reader.language.retry'),
          variant: RdButtonVariant.tonal,
          onPressed: () => unawaited(_findLanguage()),
        ),
      );
    }
    final ready = _language != null && !_busy;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyV, control: true): _paste,
      },
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(i18n.t('recruit_reader.intro'), style: _bodyStyle),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                RdButton(
                  key: const Key('tag-reader-pick'),
                  label: i18n.t('recruit_reader.pick'),
                  icon: Icons.image_outlined,
                  onPressed: ready ? _pick : null,
                ),
                RdButton(
                  key: const Key('tag-reader-paste'),
                  label: i18n.t('recruit_reader.paste'),
                  icon: Icons.content_paste,
                  onPressed: ready ? _paste : null,
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 14),
              RdToolLoading(
                i18n: i18n,
                label: i18n.t('recruit_reader.reading'),
                layout: RdStateLayout.inline,
              ),
            ] else if (outcome != null) ...[
              const SizedBox(height: 14),
              ...switch (outcome) {
                _Found() => _found(outcome),
                _Note() => _note(outcome),
              },
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _note(_Note note) {
    return [
      if (note.picture case final picture?) ...[
        _Picture(picture),
        const SizedBox(height: 14),
      ],
      RdStatePanel(
        key: const Key('tag-reader-note'),
        kind: note.failed ? RdStateKind.error : RdStateKind.empty,
        layout: RdStateLayout.left,
        surface: RdStateSurface.inner,
        title: widget.i18n.t('${note.key}.title'),
        message: widget.i18n.t('${note.key}.message'),
      ),
    ];
  }

  List<Widget> _found(_Found found) {
    final i18n = widget.i18n;
    final names = {for (final tag in widget.tags) tag.id: tag.name};
    final unsure = [
      for (final reading in found.readings)
        if (!reading.isExact) reading,
    ];
    return [
      _Picture(found.picture, readings: found.readings),
      const SizedBox(height: 14),
      RdHeading(
        i18n.t('recruit_reader.found', {'count': found.readings.length}),
        fontSize: 14,
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final reading in found.readings)
            RdChip(
              key: Key('tag-reader-tag-${reading.tagId}'),
              label: names[reading.tagId]!,
              selected: _marked.contains(reading.tagId),
              height: 38,
              leading: reading.isExact
                  ? null
                  : Icon(
                      Icons.help_outline,
                      size: 16,
                      color: RdColors.warningText,
                      semanticLabel: i18n.t('recruit_reader.unsure'),
                    ),
              onPressed: () => _toggle(reading.tagId),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        i18n.t(
          found.readings.length > recruitTagLimit
              ? 'recruit_reader.tooMany'
              : found.readings.length < recruitTagLimit
                  ? 'recruit_reader.tooFew'
                  : 'recruit_reader.check',
          {'limit': recruitTagLimit},
        ),
        style: RdText.caption,
      ),
      if (unsure.isNotEmpty) ...[
        const SizedBox(height: 12),
        RdInset(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                i18n.t('recruit_reader.unsure'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: RdColors.warningText,
                ),
              ),
              for (final reading in unsure) ...[
                const SizedBox(height: 4),
                Text(
                  i18n.t('recruit_reader.readAs', {
                    'tag': names[reading.tagId]!,
                    'text': reading.text,
                  }),
                  style: _bodyStyle,
                ),
              ],
              const SizedBox(height: 6),
              Text(i18n.t('recruit_reader.rule'), style: RdText.caption),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      RdButton(
        key: const Key('tag-reader-use'),
        label: i18n.t('recruit_reader.use', {'count': _marked.length}),
        icon: Icons.check,
        variant: RdButtonVariant.primary,
        expand: true,
        onPressed: _marked.isEmpty ? null : () => _use(found),
      ),
    ];
  }
}

const _bodyStyle = TextStyle(fontSize: 13, height: 1.55, color: RdColors.text2);

/// The picture that was read, to compare the tags with: the part around
/// [readings], or all of it when there are none. A format that Windows reads
/// and the app cannot show leaves no frame.
class _Picture extends StatefulWidget {
  const _Picture(this.bytes, {this.readings = const []});

  final Uint8List bytes;
  final List<RecruitTagReading> readings;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  ui.Image? _image;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_decode());
  }

  @override
  void didUpdateWidget(_Picture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) {
      _failed = false;
      unawaited(_decode());
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    final bytes = widget.bytes;
    ui.Image? image;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      image = (await codec.getNextFrame()).image;
      codec.dispose();
    } on Exception {
      image = null;
    }
    if (!mounted || !identical(bytes, widget.bytes)) {
      image?.dispose();
      return;
    }
    setState(() {
      _image?.dispose();
      _image = image;
      _failed = image == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const SizedBox.shrink();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(RdRadii.inner),
      child: ColoredBox(
        color: RdColors.surface3,
        child: CustomPaint(
          size: const Size.fromHeight(170),
          painter: switch (_image) {
            final image? => _PicturePainter(image, _part(image)),
            null => null,
          },
        ),
      ),
    );
  }

  /// The part of [image] with the tags and the buttons beside them, where a
  /// tag that was not read would stand.
  Rect _part(ui.Image image) {
    final all =
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble());
    final readings = widget.readings;
    if (readings.isEmpty) {
      return all;
    }
    final tags = [
      for (final reading in readings)
        Rect.fromLTRB(
          reading.left,
          reading.top,
          reading.right,
          reading.bottom,
        ),
    ].reduce((a, b) => a.expandToInclude(b));
    final line = readings
        .map((reading) => reading.bottom - reading.top)
        .reduce((a, b) => a > b ? a : b);
    final part = Rect.fromLTRB(
      tags.left - 6 * line,
      tags.top - 3 * line,
      tags.right + 6 * line,
      tags.bottom + 3 * line,
    ).intersect(all);
    return part.isEmpty ? all : part;
  }
}

/// [part] of [image], as large as fits.
class _PicturePainter extends CustomPainter {
  const _PicturePainter(this.image, this.part);

  final ui.Image image;
  final Rect part;

  @override
  void paint(Canvas canvas, Size size) {
    final fitted = applyBoxFit(BoxFit.contain, part.size, size).destination;
    canvas.drawImageRect(
      image,
      part,
      Alignment.center.inscribe(fitted, Offset.zero & size),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_PicturePainter oldDelegate) =>
      !identical(oldDelegate.image, image) || oldDelegate.part != part;
}
