import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/operator_extras.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'operator_extras_providers.dart';

/// What the `operator_extras` pack has of an operator, as [builder] shows
/// it, or why there is nothing: still loading, failed, no data of the
/// region, or none of this kind ([builder] gives null).
class OperatorExtrasLoader extends ConsumerWidget {
  const OperatorExtrasLoader({
    required this.operatorId,
    required this.i18n,
    required this.emptyKey,
    required this.builder,
    super.key,
  });

  final String operatorId;
  final NexusI18n i18n;

  /// The string for an operator without any.
  final String emptyKey;
  final Widget? Function(BuildContext context, OperatorExtras extras) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(operatorExtrasProvider(operatorId)).when(
          skipLoadingOnReload: true,
          loading: () => RdToolLoading(i18n: i18n),
          error: (error, _) => ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () => retryOperatorExtras(ref),
          ),
          data: (view) {
            final extras = view.extras;
            if (extras == null) {
              return OperatorExtrasEmpty(
                i18n: i18n,
                titleKey: 'rd.operators.detail2.extras.noData',
              );
            }
            return OperatorExtrasOwnerNote(
              i18n: i18n,
              owner: view.owner,
              child: builder(context, extras) ??
                  OperatorExtrasEmpty(i18n: i18n, titleKey: emptyKey),
            );
          },
        );
  }
}

/// The one line of a section that has nothing to show.
class OperatorExtrasEmpty extends StatelessWidget {
  const OperatorExtrasEmpty({
    required this.i18n,
    required this.titleKey,
    super.key,
  });

  final NexusI18n i18n;
  final String titleKey;

  @override
  Widget build(BuildContext context) =>
      RdStatePanel(kind: RdStateKind.empty, title: i18n.t(titleKey));
}

/// [child], on the page of another class of an operator below a note that
/// it is the operator's.
class OperatorExtrasOwnerNote extends StatelessWidget {
  const OperatorExtrasOwnerNote({
    required this.i18n,
    required this.owner,
    required this.child,
    super.key,
  });

  final NexusI18n i18n;
  final OperatorExtrasOwner owner;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final name = owner.baseName;
    if (name == null) {
      return child;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        RdNotice(
          text: i18n.t('rd.operators.detail2.extras.form', {'name': name}),
        ),
        child,
      ],
    );
  }
}
