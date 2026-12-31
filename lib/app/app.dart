import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data_sources/region_code.dart';
import '../features/search/search_entry.dart';
import '../i18n/nexus_i18n.dart';
import 'late_font_layout.dart';
import 'router.dart';
import 'theme.dart';

class ArknightNexusApp extends ConsumerWidget {
  const ArknightNexusApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'ArknightsNexus',
      theme: NexusTheme.dark(),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => LateFontLayout(
        child: _GlobalBackHandler(
          // Through the dispatcher, like the system's own back button.
          onBack: () => (ref.read(routerProvider).backButtonDispatcher
                  as RootBackButtonDispatcher)
              .didPopRoute(),
          onSearch: ref.watch(searchEnabledProvider) ? _openSearch : null,
          child: child!,
        ),
      ),
      locale: _materialLocales[ref.watch(regionProvider)],
      supportedLocales: _materialLocales.values,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
    );
  }
}

/// Ctrl+K has no context of its own below the navigator. While a dialog or a
/// sheet is open (the palette itself included) it does nothing: the page of a
/// hit would open behind it.
void _openSearch() {
  final navigator = rootNavigatorKey.currentState;
  if (navigator != null && !navigator.canPop()) {
    openSearch(navigator.context);
  }
}

/// Material/Cupertino locale for each region (the UI language follows the
/// selected region, as in the Tauri app).
const _materialLocales = <RegionCode, Locale>{
  RegionCode.kr: Locale('ko'),
  RegionCode.cn: Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  RegionCode.jp: Locale('ja'),
  RegionCode.tw: Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  RegionCode.en: Locale('en'),
};

/// Desktop affordances for going back: the mouse "back" side button and the
/// Esc key. They run the same pop as Android's system back (dialogs first,
/// then the page stack, then the shell's section rule); unlike Android,
/// nothing happens when that reaches home, so the window never closes.
///
/// Ctrl+K and Cmd+K run [onSearch] here too, so they work on every page and
/// from inside a text field.
class _GlobalBackHandler extends StatelessWidget {
  const _GlobalBackHandler({
    required this.onBack,
    required this.child,
    this.onSearch,
  });

  final Future<bool> Function() onBack;
  final Widget child;

  /// Null without a search palette.
  final VoidCallback? onSearch;

  void _back() {
    onBack();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        if (event.buttons == kBackMouseButton) {
          _back();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _back,
          if (onSearch case final onSearch?)
            for (final activator in _searchActivators) activator: onSearch,
        },
        child: Focus(
          autofocus: true,
          child: child,
        ),
      ),
    );
  }
}

const _searchActivators = [
  SingleActivator(
    LogicalKeyboardKey.keyK,
    control: true,
    includeRepeats: false,
  ),
  SingleActivator(LogicalKeyboardKey.keyK, meta: true, includeRepeats: false),
];
