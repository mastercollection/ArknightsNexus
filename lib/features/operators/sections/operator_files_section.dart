import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/archive.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/operator_archive_service.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../operator_detail_widgets.dart';
import '../operators_common.dart';
import 'operator_section.dart';

/// The archive files of an operator: recruitment contract, token and the
/// game's documents. Loads the operator's shard of the `archive` pack when
/// the tab is opened.
const operatorFilesSection = OperatorSection(
  id: 'files',
  titleKey: 'rd.operators.detail2.sections.files',
  builder: _build,
  available: true,
);

Widget _build(BuildContext context, OperatorSectionContext section) {
  final id = section.sharedId;
  final content = Consumer(
    builder: (context, ref, _) {
      final i18n = section.i18n;
      return ref.watch(operatorArchiveProvider(id)).when(
            skipLoadingOnRefresh: false,
            loading: () => RdToolLoading(i18n: i18n),
            error: (error, _) => ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(operatorArchiveProvider(id)),
            ),
            data: (archive) => archive == null || archive.sections.isEmpty
                ? RdStatePanel(
                    kind: RdStateKind.empty,
                    title: i18n.t('rd.operators.detail2.files.empty'),
                  )
                : OperatorFilesPanel(
                    key: ValueKey('files-$id'),
                    archive: archive,
                    i18n: i18n,
                    compact: section.compact,
                  ),
          );
    },
  );
  return withSharedNote(section, content);
}

/// The files of [archive]. The documents fold; the two with labelled facts
/// start open.
class OperatorFilesPanel extends StatefulWidget {
  const OperatorFilesPanel({
    required this.archive,
    required this.i18n,
    required this.compact,
    super.key,
  });

  final OperatorArchive archive;
  final NexusI18n i18n;
  final bool compact;

  @override
  State<OperatorFilesPanel> createState() => _OperatorFilesPanelState();
}

class _OperatorFilesPanelState extends State<OperatorFilesPanel> {
  /// Indexes of the open documents.
  late final Set<int> _open = {
    for (final (index, section) in widget.archive.sections.indexed)
      if (section.kind != ArchiveSectionKind.text && section.formId == null)
        index,
  };

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final archive = widget.archive;
    final source = archive.unreleasedSource;
    final sections = archive.sections;
    final allOpen = _open.length >= sections.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (source != null) OperatorTextSourceNote(i18n: i18n, source: source),
        if (archive.contractUsage.isNotEmpty ||
            archive.contractDescription.isNotEmpty)
          _QuoteCard(
            key: const ValueKey('files-contract'),
            title: i18n.t('rd.operators.detail2.files.contract'),
            lines: [archive.contractUsage, archive.contractDescription],
            source: source,
          ),
        if (archive.tokenDescription.isNotEmpty)
          _QuoteCard(
            key: const ValueKey('files-token'),
            // The item's own name ("Schwarz's Token").
            title: archive.tokenName,
            lines: [archive.tokenDescription],
            source: source,
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Expanded(
                child:
                    RdHeading(i18n.t('rd.operators.detail2.files.documents')),
              ),
              RdChip(
                key: const ValueKey('files-toggle-all'),
                label: i18n.t(
                  allOpen
                      ? 'rd.operators.detail2.files.collapseAll'
                      : 'rd.operators.detail2.files.expandAll',
                ),
                height: widget.compact ? 40 : 34,
                onPressed: () => setState(() {
                  if (allOpen) {
                    _open.clear();
                  } else {
                    _open.addAll([for (var i = 0; i < sections.length; i++) i]);
                  }
                }),
              ),
            ],
          ),
        ),
        for (final (index, section) in sections.indexed)
          OperatorTextFold(
            key: ValueKey('file-$index'),
            title: section.title,
            open: _open.contains(index),
            onToggle: () => setState(() {
              if (!_open.remove(index)) {
                _open.add(index);
              }
            }),
            chips: [
              if (archive.forms[section.formId] case final profession?)
                DetailChip.text(i18n.profession(profession)),
              ...operatorTextUnlockChips(section.unlock, archive.forms, i18n),
            ],
            child: _SectionBody(
              section: section,
              source: source,
              compact: widget.compact,
            ),
          ),
      ],
    );
  }
}

/// A short text under its title: the contract, the token.
class _QuoteCard extends StatelessWidget {
  const _QuoteCard({
    required this.title,
    required this.lines,
    required this.source,
    super.key,
  });

  final String title;
  final List<String> lines;
  final String? source;

  @override
  Widget build(BuildContext context) {
    return RdInset.section(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          RdHeading(title, fontSize: 14, color: RdColors.heading),
          for (final (index, line) in lines.indexed)
            if (line.isNotEmpty)
              OperatorGameText(
                line,
                source: source,
                style: index == 0
                    ? detailBodyStyle
                    : detailBodyStyle.copyWith(color: RdColors.text2),
              ),
        ],
      ),
    );
  }
}

class _SectionBody extends StatelessWidget {
  const _SectionBody({
    required this.section,
    required this.source,
    required this.compact,
  });

  final ArchiveSection section;
  final String? source;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final rows = section.kind == ArchiveSectionKind.text
        ? const <ArchiveRow>[]
        : archiveRowsOf(section.text);
    if (rows.isEmpty) {
      return OperatorGameText(section.text, source: source);
    }
    return section.kind == ArchiveSectionKind.exam
        ? _ExamGrid(rows: rows, source: source)
        : _FactRows(rows: rows, source: source, compact: compact);
  }
}

/// A value too long to stand beside its label or in a grid tile.
bool _isLong(String value) => value.contains('\n') || value.length > 40;

/// Label and value side by side; a paragraph goes under its label.
class _FactRows extends StatelessWidget {
  const _FactRows({
    required this.rows,
    required this.source,
    required this.compact,
  });

  final List<ArchiveRow> rows;
  final String? source;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, row) in rows.indexed)
          Container(
            padding: EdgeInsets.only(
              top: index == 0 ? 0 : 9,
              bottom: index == rows.length - 1 ? 0 : 9,
            ),
            decoration: index == 0
                ? null
                : const BoxDecoration(
                    border: Border(top: BorderSide(color: RdColors.hairline)),
                  ),
            child: _isLong(row.value) || row.label.isEmpty
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      if (row.label.isNotEmpty) _Label(row.label),
                      OperatorGameText(row.value, source: source),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      SizedBox(
                        width: compact ? 116 : 140,
                        child: _Label(row.label),
                      ),
                      Expanded(
                        child: OperatorGameText(
                          row.value,
                          source: source,
                          style: _factStyle,
                        ),
                      ),
                    ],
                  ),
          ),
      ],
    );
  }
}

const _factStyle = TextStyle(fontSize: 14, height: 1.5, color: RdColors.text);

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        height: 1.6,
        color: RdColors.secondary2,
      ),
    );
  }
}

/// The marks of the physical exam as tiles; a remark goes under them.
class _ExamGrid extends StatelessWidget {
  const _ExamGrid({required this.rows, required this.source});

  final List<ArchiveRow> rows;
  final String? source;

  @override
  Widget build(BuildContext context) {
    final marks = [
      for (final row in rows)
        if (row.label.isNotEmpty && !_isLong(row.value)) row,
    ];
    final remarks = [
      for (final row in rows)
        if (row.label.isEmpty || _isLong(row.value)) row,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (marks.isNotEmpty)
          RdAutoGrid(
            minTileWidth: 140,
            gap: 8,
            equalHeight: true,
            children: [
              for (final row in marks)
                RdInset(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    spacing: 4,
                    children: [
                      Text(
                        row.label,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: RdColors.secondary2,
                        ),
                      ),
                      OperatorGameText(
                        row.value,
                        source: source,
                        style: _factStyle.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        if (remarks.isNotEmpty)
          _FactRows(rows: remarks, source: source, compact: true),
      ],
    );
  }
}

/// A text of the game's tables in [style], with the account's nickname (or
/// the game's word for the player) where it names the player.
class OperatorGameText extends ConsumerWidget {
  const OperatorGameText(
    this.text, {
    required this.source,
    this.style = detailBodyStyle,
    super.key,
  });

  final String text;

  /// The region an unreleased operator's text is from: the word for the
  /// player is then in the text's language, not the app's.
  final String? source;
  final TextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProfileProvider).valueOrNull;
    final source = this.source;
    final language = source == null
        ? ref.watch(i18nProvider)
        : NexusI18n(RegionCode.parse(source));
    final runs = operatorTextRuns(
      addressOperatorText(
        text,
        nickname: account?.nickName ?? '',
        doctor: language.t('rd.operators.detail2.text.doctor'),
      ),
    );
    return Text.rich(
      TextSpan(
        children: [
          for (final run in runs)
            TextSpan(
              text: run.text,
              style: run.italic
                  ? const TextStyle(fontStyle: FontStyle.italic)
                  : null,
            ),
        ],
      ),
      style: style,
    );
  }
}

/// Says that the texts below are another server's, in its language.
class OperatorTextSourceNote extends StatelessWidget {
  const OperatorTextSourceNote({
    required this.i18n,
    required this.source,
    super.key,
  });

  final NexusI18n i18n;
  final String source;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        UnreleasedBadge(
          label: unreleasedLabel(i18n, source),
          tooltip: unreleasedDescription(i18n, source),
        ),
        Text(
          i18n.t(
            'rd.operators.detail2.text.source',
            {'source': source.toUpperCase()},
          ),
          style: RdText.small,
        ),
      ],
    );
  }
}

/// The chip of what [unlock] asks for; empty for a text that is open from
/// the start. [forms] is the operator's `forms`.
List<Widget> operatorTextUnlockChips(
  OperatorTextUnlock unlock,
  Map<String, String> forms,
  NexusI18n i18n,
) {
  String t(String key, [Map<String, Object?> params = const {}]) =>
      i18n.t('rd.operators.detail2.unlock.$key', params);
  return switch (unlock.kind) {
    OperatorTextUnlockKind.direct => const [],
    OperatorTextUnlockKind.trust => [
        DetailChip.text(t('trust', {'value': unlock.trust}), caution: true),
      ],
    OperatorTextUnlockKind.promotion => [
        DetailChip(
          caution: true,
          children: [
            if (rdEliteAsset(unlock.elite) != null)
              RdEliteIcon(unlock.elite, size: 16),
            Text(
              [
                t('elite', {'elite': unlock.elite}),
                if (unlock.level > 1) 'Lv.${unlock.level}',
              ].join(' '),
            ),
          ],
        ),
      ],
    OperatorTextUnlockKind.form => [
        DetailChip.text(
          forms[unlock.formId] == null
              ? t('other')
              : t(
                  'form',
                  {'class': i18n.profession(forms[unlock.formId]!)},
                ),
          caution: true,
        ),
      ],
    OperatorTextUnlockKind.other => [
        DetailChip.text(t('other'), caution: true),
      ],
  };
}

/// A card that folds: the title with its [chips] is the button, [child] is
/// built only while the card is [open].
class OperatorTextFold extends StatelessWidget {
  const OperatorTextFold({
    required this.title,
    required this.open,
    required this.onToggle,
    required this.child,
    this.chips = const [],
    super.key,
  });

  final String title;
  final List<Widget> chips;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.card);
    return Material(
      color: RdColors.surface2,
      borderRadius: radius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              borderRadius: radius,
              onTap: onToggle,
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: DetailHeaderWrap(
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.35,
                              fontWeight: FontWeight.w700,
                              color: RdColors.text,
                            ),
                          ),
                          ...chips,
                        ],
                      ),
                    ),
                    Icon(
                      open ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: RdColors.text3,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: child,
            ),
        ],
      ),
    );
  }
}
