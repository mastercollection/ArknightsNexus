import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the headhunting data says about how operators are obtained.
class OperatorObtainFlags {
  const OperatorObtainFlags({
    this.recruitOnly = const {},
    this.limited = const {},
  });

  /// Operators only public recruitment gives.
  final Set<String> recruitOnly;

  /// Operators that only limited or collaboration banners give.
  final Set<String> limited;
}

/// Empty while the pack is loading or not available.
final operatorObtainFlagsProvider = Provider<OperatorObtainFlags>(
  (ref) => const OperatorObtainFlags(),
);
