import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/admin_scaffold.dart';
import 'package:histoguessr/core/widgets/admin_sidebar.dart';

import '../helpers/fake_auth_gateway.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'admin/admin_test_env.dart';
import 'game_over/game_over_test_env.dart';
import 'guess/guess_test_app.dart';
import 'login/login_test_env.dart';
import 'play_setup/play_setup_test_env.dart';

/// Near-zero windows (a transient 1.6 x 1.6 px size while DevTools opens or
/// closes) must not throw layout overflows. The admin frame is fixed and
/// tested strictly; the other shells are probed and reported by name.
const List<Size> _tiny = [Size(1.6, 1.6), Size(40, 40), Size(150, 150)];

AdminSidebar _sidebar(bool horizontal) => AdminSidebar(
  items: const [],
  brandTag: 'admin',
  backLabel: 'back',
  onBack: () {},
  menuLabel: 'menu',
  horizontal: horizontal,
);

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(loadGoldenFonts);

  group('AdminScaffold in a tiny window', () {
    for (final size in _tiny) {
      for (final wide in [true, false]) {
        testWidgets('${size.width} x ${size.height} (no overflow)', (
          tester,
        ) async {
          await _setSize(tester, size);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: AdminScaffold(
                sidebar: _sidebar,
                title: 'Görsel havuzu',
                action: const Text('action'),
                child: const SizedBox(height: 2000, child: Text('content')),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Görsel havuzu'), findsNothing);
        });
        if (!wide) break; // the size alone decides; one test per size
      }
    }

    testWidgets('a normal window still shows the frame', (tester) async {
      await _setSize(tester, const Size(1440, 900));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AdminScaffold(
            sidebar: _sidebar,
            title: 'Görsel havuzu',
            child: const Text('content'),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Görsel havuzu'), findsOneWidget);
      expect(find.text('content'), findsOneWidget);
      expect(find.byType(AdminSidebar), findsOneWidget);
    });

    testWidgets('the real admin page survives a tiny window', (tester) async {
      final env = AdminEnv();
      await env.open(tester, size: const Size(1440, 900));
      await env.settleMore(tester);
      expect(find.text('Görsel havuzu'), findsWidgets);
      await _setSize(tester, const Size(1.6, 1.6));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await _setSize(tester, const Size(1440, 900));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Görsel havuzu'), findsWidgets);
    });
  });

  // Other shells: PROBE (reported, not asserted) so the report names what
  // still overflows. Run with `flutter test --plain-name probe`.
  group('probe: other shells in a tiny window', () {
    final shells = <String, Future<void> Function(WidgetTester, Size)>{
      'play setup': (tester, size) => PlayEnv().open(tester, size: size),
      'profile': (tester, size) => PlayEnv(
        authGateway: FakeAuthGateway(
          userId: 'perm-user-0001',
          anonymous: false,
          email: 'eren@example.com',
        ),
        initialLocation: AppRoutes.profile,
      ).open(tester, size: size),
      'login': (tester, size) =>
          LoginEnv(initialLocation: AppRoutes.login).open(tester, size: size),
      'game over': (tester, size) {
        final env = GameOverEnv()..gameIsOver();
        return env.open(tester, size: size);
      },
      'guess screen': (tester, size) async {
        final env = GuessTestEnv();
        env.api.startRounds.add(
          makeStart(makeRound(), game: makeGame(total: 0, played: 0)),
        );
        await env.pump(tester, size: size);
      },
    };
    for (final entry in shells.entries) {
      for (final size in _tiny) {
        testWidgets('probe ${entry.key} @ ${size.width}x${size.height}', (
          tester,
        ) async {
          await entry.value(tester, size);
          final ex = tester.takeException();
          // ignore: avoid_print
          print(
            'PROBE ${entry.key} @ ${size.width}x${size.height}: '
            '${ex == null ? "ok" : ex.toString().split("\n").first}',
          );
        });
      }
    }
  });
}
