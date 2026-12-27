import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _i18n = NexusI18n(RegionCode.en);

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

void _setWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Home, a tools hub and one tool page; the tool page is an [RdToolPage].
GoRouter _router({
  required String initialLocation,
  String backFallback = '/tools',
  VoidCallback? onBack,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: TextButton(
            onPressed: () => context.push('/tools/recruit'),
            child: const Text('home'),
          ),
        ),
      ),
      GoRoute(
        path: '/tools',
        builder: (context, state) => const Scaffold(body: Text('hub')),
      ),
      GoRoute(
        path: '/tools/recruit',
        builder: (context, state) => RdToolPage(
          title: 'Recruitment',
          backTooltip: _i18n.t('kit.back'),
          backFallback: backFallback,
          onBack: onBack,
          child: const Text('tool body'),
        ),
      ),
    ],
  );
}

Future<void> _pumpRouter(WidgetTester tester, GoRouter router) async {
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(home: Scaffold(body: Center(child: child))),
  );
}

void main() {
  testWidgets('a long title takes two lines on a phone', (tester) async {
    _setWindow(tester, _phone);
    Future<Text> title(String text) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RdToolPage(
              title: text,
              backTooltip: 'back',
              child: const SizedBox(),
            ),
          ),
        ),
      );
      return tester.widget<Text>(find.text(text));
    }

    expect((await title('Recruitment')).maxLines, 1);
    const long = 'The Black Flow of the Drowning Sea';
    expect((await title('$long, $long')).maxLines, 2);
    expect((await title('$long, $long')).style!.fontSize, lessThan(18));
  });

  group('toolBack', () {
    testWidgets('pops when the page was pushed', (tester) async {
      await _pumpRouter(tester, _router(initialLocation: '/'));
      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();
      expect(find.text('tool body'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('home'), findsOneWidget);
      expect(find.text('tool body'), findsNothing);
    });

    testWidgets('goes to the tools hub when there is nothing to pop',
        (tester) async {
      await _pumpRouter(tester, _router(initialLocation: '/tools/recruit'));
      expect(find.text('tool body'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('hub'), findsOneWidget);
    });

    testWidgets('goes to the given fallback', (tester) async {
      await _pumpRouter(
        tester,
        _router(initialLocation: '/tools/recruit', backFallback: '/'),
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('onBack replaces it', (tester) async {
      var calls = 0;
      await _pumpRouter(
        tester,
        _router(initialLocation: '/tools/recruit', onBack: () => calls++),
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(find.text('tool body'), findsOneWidget);
    });
  });

  group('RdToolPage', () {
    Widget page({bool scrollable = true, required Widget child}) {
      return MaterialApp(
        home: RdToolPage(
          title: 'Recruitment',
          subtitle: 'Pick up to five tags',
          backTooltip: 'Back',
          onBack: () {},
          actions: const [Icon(Icons.refresh, key: ValueKey('action'))],
          headerBottom: const Text('header bottom'),
          scrollable: scrollable,
          child: child,
        ),
      );
    }

    final tall = Column(
      children: [
        for (var i = 0; i < 60; i++)
          SizedBox(height: 40, child: Text('row $i')),
      ],
    );

    for (final size in [_phone, _desktop]) {
      final name = '${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('lays out its header and body at $name', (tester) async {
        _setWindow(tester, size);
        await tester.pumpWidget(page(child: tall));

        expect(tester.takeException(), isNull);
        expect(find.text('Recruitment'), findsOneWidget);
        expect(find.byTooltip('Back'), findsOneWidget);
        expect(find.byKey(const ValueKey('action')), findsOneWidget);
        expect(find.text('header bottom'), findsOneWidget);
        // Phones show the title alone.
        expect(
          find.text('Pick up to five tags'),
          size == _phone ? findsNothing : findsOneWidget,
        );
        expect(find.text('row 0'), findsOneWidget);

        // The body starts under the header, inside the page padding.
        final padding = rdPagePadding(tester.element(find.text('row 0')));
        final header = tester.getRect(find.byType(RdPageHeader));
        final first = tester.getRect(find.text('row 0'));
        expect(first.top, greaterThanOrEqualTo(header.bottom));
        expect(first.left, greaterThanOrEqualTo(padding.left));
        expect(first.right, lessThanOrEqualTo(size.width - padding.right));
      });

      testWidgets('scrolls a long body at $name', (tester) async {
        _setWindow(tester, size);
        await tester.pumpWidget(page(child: tall));

        await tester.drag(find.text('row 5'), const Offset(0, -1200));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.text('row 0')).bottom, lessThan(0));
        // The bar stays put on phones; the card scrolls away on wider ones.
        final header = tester.getRect(find.byType(RdPageHeader));
        if (size == _phone) {
          expect(header.top, 0);
        } else {
          expect(header.bottom, lessThan(0));
        }
      });

      testWidgets('gives a page with its own list the height at $name',
          (tester) async {
        _setWindow(tester, size);
        await tester.pumpWidget(
          page(
            scrollable: false,
            child: ListView.builder(
              key: const ValueKey('own-list'),
              itemCount: 200,
              itemExtent: 40,
              itemBuilder: (context, index) => Text('item $index'),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final header = tester.getRect(find.byType(RdPageHeader));
        final list = tester.getRect(find.byKey(const ValueKey('own-list')));
        expect(list.top, greaterThanOrEqualTo(header.bottom));
        // The list runs to the window's edge and pads its own end.
        expect(list.bottom, size.height);
        expect(find.byType(SingleChildScrollView), findsNothing);

        await tester.drag(find.text('item 3'), const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(find.text('item 0'), findsNothing);
        expect(tester.getRect(find.byType(RdPageHeader)), header);
      });
    }
  });

  group('RdToolLoading', () {
    testWidgets('titles the panel with kit.loading', (tester) async {
      await _pump(tester, const RdToolLoading(i18n: _i18n));

      expect(find.text('Loading...'), findsOneWidget);
      final panel = tester.widget<RdStatePanel>(find.byType(RdStatePanel));
      expect(panel.kind, RdStateKind.loading);
      expect(panel.layout, RdStateLayout.centered);
    });

    testWidgets('takes a label and a layout', (tester) async {
      await _pump(
        tester,
        const RdToolLoading(
          i18n: _i18n,
          label: 'Loading events',
          layout: RdStateLayout.left,
        ),
      );

      expect(find.text('Loading events'), findsOneWidget);
      expect(find.text('Loading...'), findsNothing);
      expect(
        tester.widget<RdStatePanel>(find.byType(RdStatePanel)).layout,
        RdStateLayout.left,
      );
    });
  });

  group('ToolFailureView', () {
    const texts = {
      PackUnavailableReason.notPublished:
          'This data is not published for this server yet.',
      PackUnavailableReason.formatMismatch:
          'This data needs a newer version of the app.',
      PackUnavailableReason.network:
          'No connection. Connect to the internet and try again.',
      PackUnavailableReason.invalid:
          'The downloaded data was damaged. Try again.',
    };

    for (final reason in PackUnavailableReason.values) {
      testWidgets('explains a pack that is ${reason.name}', (tester) async {
        await _pump(
          tester,
          ToolFailureView(
            i18n: _i18n,
            error: PackUnavailableFailure(
              'pack events: internal detail',
              packId: 'events',
              reason: reason,
            ),
          ),
        );

        expect(find.text('Could not load this'), findsOneWidget);
        expect(find.text(texts[reason]!), findsOneWidget);
        expect(find.textContaining('internal detail'), findsNothing);
        expect(
          tester.widget<RdStatePanel>(find.byType(RdStatePanel)).kind,
          RdStateKind.error,
        );
      });
    }

    test('every locale has its own text for every reason', () {
      for (final region in RegionCode.values) {
        final i18n = NexusI18n(region);
        final seen = <String>{};
        for (final reason in PackUnavailableReason.values) {
          final key = 'kit.pack.${reason.name}';
          final text = i18n.t(key);
          expect(text, isNot(key), reason: '${region.value} $key');
          expect(seen.add(text), isTrue, reason: '${region.value} $key');
        }
      }
    });

    for (final (error, text) in const [
      (
        NetworkFailure('GET https://x failed: ClientException'),
        'No connection. Connect to the internet and try again.',
      ),
      (
        NetworkFailure('GET https://x failed with HTTP 404', statusCode: 404),
        'The server does not have this data.',
      ),
      (
        NetworkFailure('GET https://x failed with HTTP 503', statusCode: 503),
        'The server reported an error (HTTP 503). Try again later.',
      ),
      (
        ParseFailure('Unexpected character', source: 'https://x'),
        'The downloaded data was damaged. Try again.',
      ),
    ]) {
      testWidgets('says "$text" instead of the technical message',
          (tester) async {
        for (final layout in RdStateLayout.values) {
          await _pump(
            tester,
            ToolFailureView(i18n: _i18n, error: error, layout: layout),
          );
          expect(find.text('Could not load this'), findsOneWidget);
          expect(find.text(text), findsOneWidget);
          expect(find.textContaining('https://x'), findsNothing);
        }
      });
    }

    testWidgets('shows the message of another AppFailure', (tester) async {
      await _pump(
        tester,
        const ToolFailureView(i18n: _i18n, error: CacheFailure('disk full')),
      );

      expect(find.text('disk full'), findsOneWidget);
    });

    testWidgets('shows any other error as text', (tester) async {
      await _pump(
        tester,
        ToolFailureView(i18n: _i18n, error: StateError('no element')),
      );

      expect(find.text('Bad state: no element'), findsOneWidget);
    });

    testWidgets('puts any other error on the detail line of the left layout',
        (tester) async {
      await _pump(
        tester,
        ToolFailureView(
          i18n: _i18n,
          error: StateError('no element'),
          layout: RdStateLayout.left,
        ),
      );

      final panel = tester.widget<RdStatePanel>(find.byType(RdStatePanel));
      expect(panel.detail, 'Bad state: no element');
      expect(panel.message, isNull);
      expect(find.text('Bad state: no element'), findsOneWidget);
    });

    testWidgets('has no button without onRetry', (tester) async {
      await _pump(
        tester,
        const ToolFailureView(i18n: _i18n, error: CacheFailure('broken')),
      );

      expect(find.byType(RdButton), findsNothing);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('the retry button calls onRetry', (tester) async {
      var retries = 0;
      await _pump(
        tester,
        ToolFailureView(
          i18n: _i18n,
          error: const PackUnavailableFailure(
            'offline',
            packId: 'events',
            reason: PackUnavailableReason.network,
          ),
          onRetry: () => retries++,
        ),
      );

      await tester.tap(find.text('Try again'));
      await tester.pump();

      expect(retries, 1);
    });

    for (final size in [_phone, _desktop]) {
      testWidgets('fits a tool page at ${size.width.toInt()} wide',
          (tester) async {
        _setWindow(tester, size);
        await tester.pumpWidget(
          MaterialApp(
            home: RdToolPage(
              title: 'Events',
              backTooltip: 'Back',
              onBack: () {},
              child: ToolFailureView(
                i18n: const NexusI18n(RegionCode.jp),
                error: const PackUnavailableFailure(
                  'offline',
                  packId: 'events',
                  reason: PackUnavailableReason.network,
                ),
                onRetry: () {},
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('読み込めませんでした'), findsOneWidget);
        expect(find.text('再試行'), findsOneWidget);
      });
    }
  });
}
