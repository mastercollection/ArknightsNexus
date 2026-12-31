import 'package:intl/intl.dart';

import '../../i18n/nexus_i18n.dart';

final _countFormat = NumberFormat('#,##0', 'en_US');

/// `12,345`.
String formatFarmCount(num value) => _countFormat.format(value);

/// Sanity per item with the digits that still mean something: `4.82`,
/// `27.6`, `483`.
String formatSanityPerItem(double value) {
  if (value < 10) {
    return value.toStringAsFixed(2);
  }
  if (value < 100) {
    return value.toStringAsFixed(1);
  }
  return formatFarmCount(value.round());
}

/// Items per clear as a percentage: `2.84%`, `75.7%`, `400%`. Above 100%
/// a clear gives more than one.
String formatDropRate(double rate) {
  final percent = rate * 100;
  if (percent >= 100) {
    return '${formatFarmCount(percent.round())}%';
  }
  return '${percent.toStringAsFixed(percent < 10 ? 2 : 1)}%';
}

/// A chance from the tables (`0.1`) as `10%`.
String formatChance(double chance) {
  final percent = chance * 100;
  return percent == percent.roundToDouble()
      ? '${percent.round()}%'
      : '${percent.toStringAsFixed(1)}%';
}

/// `2026-12-25 20:30` in the device's time zone.
String formatFarmTime(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Short name of a weekday as the tables number them (1 Monday ... 7
/// Sunday).
String farmDayLabel(NexusI18n i18n, int day) => i18n.t('farm.day.$day');
