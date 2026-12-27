import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_planner_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../gacha/gacha_widgets.dart';
import 'gacha_planner_widgets.dart';

/// Asks for a banner of the user's own, or changes [banner]; null when it is
/// closed without saving.
Future<GachaCustomBanner?> showGachaCustomSheet(
  BuildContext context, {
  required String id,
  required int today,
  GachaCustomBanner? banner,
}) {
  return showRdSheet<GachaCustomBanner>(
    context: context,
    builder: (_) => _CustomSheet(id: id, today: today, banner: banner),
  );
}

class _CustomSheet extends ConsumerStatefulWidget {
  const _CustomSheet({
    required this.id,
    required this.today,
    required this.banner,
  });

  final String id;
  final int today;
  final GachaCustomBanner? banner;

  @override
  ConsumerState<_CustomSheet> createState() => _CustomSheetState();
}

class _CustomSheetState extends ConsumerState<_CustomSheet> {
  late final _name = TextEditingController(text: widget.banner?.name ?? '');
  late int _day = widget.banner?.day ?? widget.today + 30;
  late String _type =
      widget.banner?.ruleType ?? GachaCustomBanner.ruleTypes.first;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date(_day < widget.today ? widget.today : _day),
      firstDate: _date(widget.today),
      // A plan for longer than that says nothing.
      lastDate: _date(widget.today + 3 * 366),
    );
    if (picked != null && mounted) {
      setState(() => _day = gachaDayOf(picked));
    }
  }

  static DateTime _date(int day) {
    final date = gachaDateOf(day);
    return DateTime(date.year, date.month, date.day);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    String typeLabel(String type) => switch (type) {
          'SINGLE' || 'DOUBLE' => i18n.t('gacha_planner.type.$type'),
          _ => gachaKindLabel(
              i18n,
              GachaPool(
                id: '',
                name: '',
                ruleType: type,
                openTime: 0,
                endTime: 0,
              ),
            ),
        };
    return RdSheetFrame(
      title: i18n.t(
        widget.banner == null
            ? 'gacha_planner.custom.add'
            : 'gacha_planner.custom.edit',
      ),
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(i18n.t('gacha_planner.custom.name'), style: gachaPlannerNote),
          const SizedBox(height: 6),
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: RdColors.field,
              borderRadius: BorderRadius.circular(RdRadii.control),
              border: Border.all(color: RdColors.border),
            ),
            child: RdFieldSemantics(
              label: i18n.t('gacha_planner.custom.name'),
              child: TextField(
                key: const Key('gp-custom-name'),
                controller: _name,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(gachaPlanMaxName),
                ],
                textInputAction: TextInputAction.done,
                style: const TextStyle(fontSize: 15, color: RdColors.text),
                cursorColor: RdColors.accent,
                textAlignVertical: TextAlignVertical.center,
                decoration: rdBoxedInput(
                  height: 44,
                  left: 14,
                  right: 14,
                  hintText: i18n.t('gacha_planner.custom.name.hint'),
                  hintStyle:
                      const TextStyle(fontSize: 15, color: RdColors.text3),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(i18n.t('gacha_planner.custom.date'), style: gachaPlannerNote),
          const SizedBox(height: 6),
          RdButton(
            key: const Key('gp-custom-date'),
            label: gachaPlannerDate(_day),
            icon: Icons.calendar_today_outlined,
            expand: true,
            onPressed: _pickDate,
          ),
          const SizedBox(height: 14),
          Text(i18n.t('gacha_planner.custom.type'), style: gachaPlannerNote),
          const SizedBox(height: 6),
          RdSelect<String>(
            key: const Key('gp-custom-type'),
            label: i18n.t('gacha_planner.custom.type'),
            value: _type,
            height: 44,
            fontSize: 14,
            options: [
              for (final type in GachaCustomBanner.ruleTypes)
                RdSelectOption(type, typeLabel(type)),
            ],
            onChanged: (type) => setState(() => _type = type),
          ),
          const SizedBox(height: 8),
          Text(i18n.t('gacha_planner.custom.note'), style: gachaPlannerNote),
          const SizedBox(height: 18),
          RdButton(
            key: const Key('gp-custom-save'),
            label: i18n.t('gacha_planner.custom.save'),
            variant: RdButtonVariant.primary,
            expand: true,
            onPressed: () => Navigator.of(context).pop(
              GachaCustomBanner(
                id: widget.id,
                name: _name.text.trim(),
                day: _day,
                ruleType: _type,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
