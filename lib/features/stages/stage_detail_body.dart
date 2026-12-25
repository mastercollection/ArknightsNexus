import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/level_ref.dart';

sealed class StageViewSource {
  const StageViewSource();
}

/// A stage of the region's stage table.
final class StageSource extends StageViewSource {
  const StageSource(this.stageId);

  final String stageId;
}

/// Any level file (a mode's operation, a contract map, a paradox simulation).
final class LevelSource extends StageViewSource {
  const LevelSource(this.ref);

  final LevelRef ref;
}

/// Everything the stage page shows under the app shell: header, numbers,
/// rewards, map with playback, enemies. It changes no route itself.
class StageDetailBody extends ConsumerStatefulWidget {
  const StageDetailBody({
    required this.source,
    required this.onBack,
    this.onVariant,
    super.key,
  });

  final StageViewSource source;

  /// The header's back button.
  final VoidCallback onBack;

  /// A variant chip was picked (the variant's stage id). Null hides the chips.
  final ValueChanged<String>? onVariant;

  @override
  ConsumerState<StageDetailBody> createState() => _StageDetailBodyState();
}

class _StageDetailBodyState extends ConsumerState<StageDetailBody> {
  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
