import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/skin_service.dart';
import 'skins_filter.dart';

String _two(int value) => value.toString().padLeft(2, '0');

/// `2026-04-14`, in the device's time zone.
String formatSkinDate(int seconds) {
  final time = skinTimeOf(seconds);
  return '${time.year}-${_two(time.month)}-${_two(time.day)}';
}

/// `2026-04-14 – 05-04`; the end keeps its year when it differs.
String formatOutfitSale(OutfitSale sale) {
  final end = skinTimeOf(sale.end);
  final endText = skinTimeOf(sale.start).year == end.year
      ? '${_two(end.month)}-${_two(end.day)}'
      : formatSkinDate(sale.end);
  return '${formatSkinDate(sale.start)} – $endText';
}

String skinTraitLabel(NexusI18n i18n, SkinTrait trait) =>
    i18n.t('skins.trait.${trait.name}');

/// "Elite 2", with the class of a further form: "Elite 2 · Guard".
String operatorArtLabel(NexusI18n i18n, OperatorArt art) {
  final label = art.elite == 0
      ? i18n.t('skins.art.elite0')
      : i18n.t('skins.art.elite', {'elite': art.elite});
  final form = art.formProfession;
  return form == null ? label : '$label · ${i18n.profession(form)}';
}

/// What to call any art: the outfit's name or [operatorArtLabel].
String skinArtLabel(NexusI18n i18n, SkinArt art) => switch (art) {
      Outfit() => art.name,
      OperatorArt() => operatorArtLabel(i18n, art),
    };
