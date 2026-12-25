import '../../../domain/packs/pack_spec.dart';
import 'events_pack.dart';
import 'level_index_pack.dart';

/// Every data pack of the app, enabled or not. The site generator builds the
/// enabled ones for each region (`tool/src/pack_builder.dart`); the app loads
/// them through `PackService`.
///
/// A feature replaces its placeholder in its own `<id>_pack.dart`; this list
/// does not change for that.
const List<PackSpec<Object?>> nexusPackSpecs = [
  eventsPack,
  eventsMissionsPack,
  levelIndexPack,
];
