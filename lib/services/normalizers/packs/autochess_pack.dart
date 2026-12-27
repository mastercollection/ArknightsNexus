import '../../../domain/packs/autochess.dart';
import '../../../domain/packs/pack_spec.dart';

/// The seasons of the Stronghold Protocol; see [AutochessData].
const autochessPack = AutochessPackSpec();

/// Has its final type, so that the screens compile against it; nothing
/// builds or loads it before it is [enabled].
final class AutochessPackSpec extends PackSpec<AutochessData> {
  const AutochessPackSpec();

  @override
  String get id => 'autochess';

  @override
  int get formatVersion => 1;

  @override
  bool get enabled => false;

  @override
  List<String> get tables => const [];

  @override
  Map<String, AutochessData> normalize(PackInput input) => const {};

  @override
  Map<String, Object?> encode(AutochessData data) => data.toJson();

  @override
  AutochessData decode(Map<String, Object?> json) =>
      AutochessData.fromJson(json);
}
