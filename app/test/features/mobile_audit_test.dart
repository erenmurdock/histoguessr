import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/widgets/avatar_button.dart';
import 'package:histoguessr/core/widgets/qr_code_box.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../helpers/fake_auth_gateway.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../helpers/tap_target_audit.dart';
import 'admin/admin_test_env.dart';
import 'game_over/game_over_test_env.dart';
import 'guess/guess_test_app.dart';
import 'login/login_test_env.dart';
import 'play_setup/play_setup_test_env.dart';

/// Phone / tablet audit (A9.1b): every page except the guess screen (A9.1a)
/// at 360x740, 390x844, 768x1024 and 932x430 (a phone held sideways): no
/// overflow, and every tap target is at least 44x44 by the semantics tree
/// (`smallTapTargets`). The semantics tree covers EVERY interactive
/// widget (InteractiveSurface, raw GestureDetector / InkWell, text fields,
/// sliders, menu items), not only our own surface.
const Map<String, Size> _sizes = {
  '360x740': Size(360, 740),
  '390x844': Size(390, 844),
  '768x1024': Size(768, 1024),
  '932x430 landscape': Size(932, 430),
};

/// The other sizes the A12.4b pages are designed for (no admin pages).
const Map<String, Size> _pageSizes = {
  '390x664': Size(390, 664),
  '1024x768': Size(1024, 768),
  '1440x900': Size(1440, 900),
  '1536x730': Size(1536, 730),
  '1920x910': Size(1920, 910),
};

FakeAuthGateway _permanent() => FakeAuthGateway(
  userId: 'perm-user-0001',
  anonymous: false,
  email: 'eren@example.com',
  name: 'Eren Makraç',
);

final Finder _editIdentity = find.byKey(const ValueKey('edit-identity'));

Future<void> _audit(WidgetTester tester) async {
  // A RenderFlex overflow is reported as a test exception.
  expect(tester.takeException(), isNull);
  expect(smallTapTargets(tester), isEmpty, reason: 'targets under 44 px');
}

void main() {
  setUpAll(loadGoldenFonts);

  for (final entry in {..._sizes, ..._pageSizes}.entries) {
    final size = entry.value;
    final at = entry.key;

    group('at $at', () {
      testWidgets('play setup', (tester) async {
        final handle = tester.ensureSemantics();
        final env = PlayEnv();
        await env.open(tester, size: size);
        await _audit(tester);
        handle.dispose();
      });

      for (final state in DailyState.values) {
        testWidgets('daily, ${state.name}', (tester) async {
          final handle = tester.ensureSemantics();
          final env = PlayEnv(initialLocation: AppRoutes.daily);
          env.api.dailyStatuses.add(makeDailyStatus(state: state));
          await env.open(tester, size: size);
          await _audit(tester);
          handle.dispose();
        });
      }

      testWidgets('game over', (tester) async {
        final handle = tester.ensureSemantics();
        final env = GameOverEnv();
        env.gameIsOver();
        await env.open(tester, size: size);
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('login (guest)', (tester) async {
        final handle = tester.ensureSemantics();
        final env = LoginEnv(initialLocation: AppRoutes.login);
        await env.open(tester, size: size);
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('login (code sent, legal links)', (tester) async {
        final handle = tester.ensureSemantics();
        final env = LoginEnv(initialLocation: AppRoutes.login);
        await env.open(tester, size: size);
        await tester.enterText(find.byType(TextField), 'ada@example.com');
        await tester.pump();
        await tester.ensureVisible(find.text('Giriş kodu gönder'));
        await tester.pump();
        await tester.tap(find.text('Giriş kodu gönder'));
        await env.settle(tester);
        expect(find.text('Kod gönderildi'), findsOneWidget);
        expect(find.byKey(const ValueKey('legal-link-kvkk')), findsOneWidget);
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('login (re-authentication, legal links)', (tester) async {
        final handle = tester.ensureSemantics();
        final env = LoginEnv(
          gateway: _permanent(),
          initialLocation: '${AppRoutes.login}?donus=%2Fprofil&dogrula=1',
        );
        await env.open(tester, size: size);
        expect(find.byKey(const ValueKey('legal-link-terms')), findsOneWidget);
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('profile', (tester) async {
        final handle = tester.ensureSemantics();
        final env = PlayEnv(
          authGateway: _permanent(),
          initialLocation: AppRoutes.profile,
        );
        await env.open(tester, size: size);
        await env.settle(tester);
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('profile: name and avatar dialog (A12.4b)', (tester) async {
        final handle = tester.ensureSemantics();
        final env = PlayEnv(
          authGateway: _permanent(),
          initialLocation: AppRoutes.profile,
        );
        await env.open(tester, size: size);
        await env.settle(tester);
        await tester.ensureVisible(_editIdentity);
        await tester.pump();
        await tester.tap(_editIdentity);
        await env.settle(tester);
        expect(find.byKey(const ValueKey('identity-save')), findsOneWidget);
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('profile: delete-account dialog', (tester) async {
        final handle = tester.ensureSemantics();
        final env = PlayEnv(
          authGateway: _permanent(),
          initialLocation: AppRoutes.profile,
        );
        await env.open(tester, size: size);
        await env.settle(tester);
        await tester.ensureVisible(find.text('Hesabımı sil'));
        await tester.pump();
        await tester.tap(find.text('Hesabımı sil'));
        await env.settle(tester);
        await _audit(tester);
        handle.dispose();
      });

      if (_pageSizes.containsKey(at)) return;

      testWidgets('nickname + avatar setup (A11.0a)', (tester) async {
        final handle = tester.ensureSemantics();
        final env = PlayEnv(
          authGateway: _permanent(),
          initialLocation: '${AppRoutes.profileSetup}?donus=/oyna',
        );
        env.api.myProfile = makeMyProfile(
          displayName: 'Kâşif1234',
          needsSetup: true,
        );
        await env.open(tester, size: size);
        await env.settle(tester);
        expect(find.text('Takma adını ve avatarını seç'), findsOneWidget);
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('admin: image pool', (tester) async {
        final handle = tester.ensureSemantics();
        final env = AdminEnv();
        await env.open(tester, size: size);
        await env.settleMore(tester);
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('admin: MFA enrolment', (tester) async {
        final handle = tester.ensureSemantics();
        final env = AdminEnv(status: AdminEnv.adminNoFactor);
        await env.open(tester, size: size);
        await env.settleMore(tester);
        expect(env.path, '/admin/mfa');
        await _audit(tester);
        handle.dispose();
      });

      testWidgets('admin: MFA verification', (tester) async {
        final handle = tester.ensureSemantics();
        final env = AdminEnv(status: AdminEnv.adminAal1);
        await env.open(tester, size: size);
        await env.settleMore(tester);
        await _audit(tester);
        handle.dispose();
      });
    });
  }

  group('soft keyboard (simulated insets, 360x740, keyboard 300 px)', () {
    const window = Size(360, 740);
    const keyboard = 300.0;

    /// Opens the keyboard (view insets), focuses [field] and checks that it
    /// is fully visible above the keyboard and the page did not overflow.
    Future<void> expectFieldAboveKeyboard(
      WidgetTester tester,
      Finder field,
      Future<void> Function() settle,
    ) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      addTearDown(tester.view.resetViewInsets);
      await tester.ensureVisible(field);
      await tester.tap(field);
      await settle();
      await tester.pump(const Duration(milliseconds: 400));
      final rect = tester.getRect(field);
      expect(tester.takeException(), isNull);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(
        rect.bottom,
        lessThanOrEqualTo(window.height - keyboard),
        reason: 'the focused field must sit above the keyboard',
      );
    }

    testWidgets('login e-mail field', (tester) async {
      final env = LoginEnv(initialLocation: AppRoutes.login);
      await env.open(tester, size: window);
      await expectFieldAboveKeyboard(
        tester,
        find.byType(TextField).first,
        () => env.settle(tester),
      );
    });

    testWidgets('login code field, with its button (A12.6)', (tester) async {
      final env = LoginEnv(initialLocation: AppRoutes.login);
      await env.open(tester, size: window);
      await tester.enterText(find.byType(TextField), 'ada@example.com');
      await tester.ensureVisible(find.text('Giriş kodu gönder'));
      await tester.pump();
      await tester.tap(find.text('Giriş kodu gönder'));
      await env.settle(tester);
      await expectFieldAboveKeyboard(
        tester,
        find.byType(TextField),
        () => env.settle(tester),
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('login-code-submit'))).bottom,
        lessThanOrEqualTo(window.height - keyboard),
      );
    });

    testWidgets('profile display name field', (tester) async {
      final env = PlayEnv(
        authGateway: _permanent(),
        initialLocation: AppRoutes.profile,
      );
      await env.open(tester, size: window);
      await env.settle(tester);
      // The name is edited in a full-screen dialog on phones (A12.4b).
      await tester.ensureVisible(_editIdentity);
      await tester.pump();
      await tester.tap(_editIdentity);
      await env.settle(tester);
      await expectFieldAboveKeyboard(
        tester,
        find.byType(TextField).first,
        () => env.settle(tester),
      );
    });

    testWidgets('nickname field on the setup screen (A11.0a)', (tester) async {
      final env = PlayEnv(
        authGateway: _permanent(),
        initialLocation: '${AppRoutes.profileSetup}?donus=/oyna',
      );
      env.api.myProfile = makeMyProfile(needsSetup: true);
      await env.open(tester, size: window);
      await env.settle(tester);
      await expectFieldAboveKeyboard(
        tester,
        find.byType(TextField).first,
        () => env.settle(tester),
      );
    });

    testWidgets('delete-account confirmation field', (tester) async {
      final env = PlayEnv(
        authGateway: _permanent(),
        initialLocation: AppRoutes.profile,
      );
      await env.open(tester, size: window);
      await env.settle(tester);
      await tester.ensureVisible(find.text('Hesabımı sil'));
      await tester.pump();
      await tester.tap(find.text('Hesabımı sil'));
      await env.settle(tester);
      await expectFieldAboveKeyboard(
        tester,
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
        () => env.settle(tester),
      );
    });

    testWidgets('admin MFA code field', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await env.open(tester, size: window);
      await env.settleMore(tester);
      await expectFieldAboveKeyboard(
        tester,
        find.byType(TextField).first,
        () => env.settleMore(tester),
      );
    });
  });

  group('first-game tour (A11.0b)', () {
    for (final entry in _sizes.entries) {
      for (final step in [0, 1, 2, 3]) {
        testWidgets('${entry.key}, step ${step + 1}', (tester) async {
          final handle = tester.ensureSemantics();
          final env = GuessTestEnv(
            onboarding: FakeOnboardingStorage(seen: false),
          );
          env.api.startRounds.add(makeStart(makeRound(), game: makeGame()));
          await env.pump(tester, size: entry.value);
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
          for (var i = 0; i < step; i++) {
            await tester.tap(find.byKey(const ValueKey('tour-next')));
            for (var j = 0; j < 4; j++) {
              await tester.pump(const Duration(milliseconds: 50));
            }
          }
          expect(find.byKey(const ValueKey('tour-card')), findsOneWidget);
          await _audit(tester);
          // The card stays inside the window.
          final rect = tester.getRect(find.byKey(const ValueKey('tour-card')));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(entry.value.width));
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.bottom, lessThanOrEqualTo(entry.value.height));
          handle.dispose();
        });
      }
      testWidgets('${entry.key}, the help button is a 44 px target', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final env = GuessTestEnv();
        env.api.startRounds.add(makeStart(makeRound(), game: makeGame()));
        await env.pump(tester, size: entry.value);
        await _audit(tester);
        handle.dispose();
      });
    }
  });

  group('the audit itself', () {
    testWidgets('catches small raw widgets (GestureDetector, Checkbox)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                GestureDetector(
                  onTap: () {},
                  child: Semantics(
                    button: true,
                    label: 'tiny',
                    child: const SizedBox(width: 30, height: 30),
                  ),
                ),
                Checkbox(
                  value: false,
                  onChanged: (_) {},
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ),
      );
      final small = smallTapTargets(tester);
      expect(small.map((t) => t.label), contains('tiny'));
      expect(small.length, greaterThanOrEqualTo(2)); // the check box too
      handle.dispose();
    });

    for (final entry in _sizes.entries) {
      testWidgets('profile avatar menu is open, ${entry.key}', (tester) async {
        final handle = tester.ensureSemantics();
        final env = PlayEnv(
          authGateway: _permanent(),
          initialLocation: AppRoutes.profile,
        );
        await env.open(tester, size: entry.value);
        await env.settle(tester);
        await tester.tap(find.byType(AvatarButton));
        await env.settle(tester);
        expect(find.text('Çıkış yap'), findsWidgets);
        await _audit(tester);
        handle.dispose();
      });
    }
  });

  group('MFA QR code on a phone (360 px)', () {
    testWidgets('stays at least 200 px, black on white, with its margin', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await env.open(tester, size: const Size(360, 740));
      await env.settleMore(tester);
      final box = find.byType(QrCodeBox);
      expect(box, findsOneWidget);
      final size = tester.getSize(box);
      expect(size.width, greaterThanOrEqualTo(200));
      expect(size.height, size.width);
      // Not squeezed by the narrow card: the box fits inside the screen.
      final rect = tester.getRect(box);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
      // Black modules on white and a margin of exactly four modules, also at
      // this width.
      final view = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(view.backgroundColor, const Color(0xFFFFFFFF));
      expect(view.eyeStyle.color, const Color(0xFF000000));
      expect(view.dataModuleStyle.color, const Color(0xFF000000));
      final padding = view.padding;
      expect(padding.left, padding.top);
      expect(padding.left % 4, 0, reason: 'a whole number of 4-module margin');
      expect(tester.getSize(find.byType(QrImageView)).width, size.width);
      expect(tester.takeException(), isNull);
    });
  });
}
