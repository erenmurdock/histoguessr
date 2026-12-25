import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/profile_models.dart';
import 'package:histoguessr/core/locale/locale_controller.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/avatar_button.dart';
import 'package:histoguessr/core/widgets/avatar_image.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/legal_links.dart';
import 'package:histoguessr/features/profile/delete_account_dialog.dart';
import 'package:histoguessr/features/profile/profile_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import '../play_setup/play_setup_test_env.dart';

FakeAuthGateway permanentGateway() => FakeAuthGateway(
  userId: 'perm-user-0001',
  anonymous: false,
  email: 'eren@example.com',
  name: 'Eren Makraç',
);

PlayEnv profileEnv({FakeAuthGateway? gateway, Locale? locale}) => PlayEnv(
  authGateway: gateway ?? permanentGateway(),
  initialLocation: AppRoutes.profile,
  locale: locale ?? const Locale('tr'),
);

AppButton buttonLabelled(WidgetTester tester, String label) =>
    tester.widget<AppButton>(find.widgetWithText(AppButton, label));

Finder dialogField() => find.descendant(
  of: find.byType(DeleteAccountDialog),
  matching: find.byType(TextField),
);

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Finder board(String text) =>
    find.byWidgetPredicate((w) => w is FlapBoard && w.text == text);

/// The nickname + avatar form opens from the button under the name.
Future<void> openIdentity(WidgetTester tester, PlayEnv env) async {
  await tester.tap(find.byKey(const ValueKey('edit-identity')));
  await env.settle(tester);
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('legal links (A9.3b)', () {
    testWidgets('settings end with the three links, opened in a new tab', (
      tester,
    ) async {
      final env = profileEnv();
      await env.open(tester);
      await env.settle(tester);
      for (final name in ['terms', 'privacy', 'kvkk']) {
        final f = find.byKey(ValueKey('legal-link-$name'));
        expect(f, findsOneWidget, reason: name);
        await tester.ensureVisible(f);
        await tester.tap(f);
      }
      expect(env.share.opened.map((u) => u.path), [
        '/kosullar',
        '/gizlilik',
        '/kvkk',
      ]);
      expect(env.path, '/profil');
      expect(find.text('Koşullar'), findsOneWidget);
      expect(find.text('Gizlilik'), findsOneWidget);
      expect(find.text('KVKK'), findsOneWidget);
    });

    testWidgets('English labels', (tester) async {
      final env = profileEnv(locale: const Locale('en'));
      await env.open(tester);
      await env.settle(tester);
      expect(find.text('Terms'), findsOneWidget);
      expect(find.text('Privacy'), findsOneWidget);
    });
  });

  group('access', () {
    testWidgets('a guest is sent to the login page and brought back here', (
      tester,
    ) async {
      final env = PlayEnv(initialLocation: AppRoutes.profile);
      await env.open(tester);
      expect(env.path, '/giris');
      expect(
        env.router.routerDelegate.currentConfiguration.uri.queryParameters,
        {'donus': '/profil'},
      );
      expect(env.api.calls, isNot(contains('getProfileOverview')));
    });

    testWidgets('a permanent account loads the overview', (tester) async {
      final env = profileEnv();
      await env.open(tester);
      expect(env.path, '/profil');
      expect(env.api.overviewCalls, 1);
    });

    testWidgets('the skeleton shows while loading', (tester) async {
      final env = profileEnv();
      env.api.overviewGate = Completer<void>();
      await env.open(tester);
      expect(find.text('Ada Lovelace'), findsNothing);
      env.api.overviewGate!.complete();
      await env.settle(tester);
      expect(find.text('Ada Lovelace'), findsWidgets);
    });

    testWidgets('a load error shows the message and Try again', (tester) async {
      final env = profileEnv();
      env.api.overview = const NetworkError();
      await env.open(tester);
      expect(find.text('Tekrar dene'), findsOneWidget);
      env.api.overview = makeOverview();
      await tester.tap(find.text('Tekrar dene'));
      await env.settle(tester);
      expect(find.text('Ada Lovelace'), findsWidgets);
    });
  });

  group('content', () {
    testWidgets('profile card, stats, eras and recent games', (tester) async {
      final env = profileEnv();
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.text('Ada Lovelace'), findsWidgets);
      expect(find.text('Mart 2026\'dan beri oynuyor'), findsOneWidget);
      expect(find.text('Oynanan oyun'), findsOneWidget);
      expect(board('7'), findsOneWidget);
      expect(board('24.310'), findsOneWidget);
      expect(board('38.200'), findsOneWidget);
      expect(find.text('Günlük seri'), findsOneWidget);
      expect(board('3'), findsOneWidget);
      expect(find.bySemanticsLabel('Günlük seri: 3 gün'), findsOneWidget);
      expect(find.text('Dönemlere göre başarın'), findsOneWidget);
      expect(find.text('3.100'), findsOneWidget);
      expect(find.text('7.400'), findsOneWidget);
      expect(find.text('–'), findsNWidgets(3));
      expect(
        find.textContaining('En güçlü dönemin 19. yüzyıl'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Orta Çağ döneminden birkaç oyun'),
        findsOneWidget,
      );
      expect(find.text('Son oyunlar'), findsOneWidget);
      expect(find.text('Günlük oyun'), findsOneWidget);
      expect(find.text('Serbest · Antik, Orta Çağ, Avrupa'), findsOneWidget);
      expect(find.text('Serbest · Tüm dönemler'), findsOneWidget);
      expect(find.text('31.000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('English texts', (tester) async {
      final env = profileEnv(locale: const Locale('en'));
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.text('Playing since March 2026'), findsOneWidget);
      expect(find.text('Games played'), findsOneWidget);
      expect(find.bySemanticsLabel('Daily streak: 3 days'), findsOneWidget);
      expect(find.text('Recent games'), findsOneWidget);
    });

    testWidgets('a single streak day is singular', (tester) async {
      final env = profileEnv();
      env.api.overview = makeOverview(dailyStreak: 1);
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.bySemanticsLabel('Günlük seri: 1 gün'), findsOneWidget);
    });

    testWidgets('too little era data gives the general tip', (tester) async {
      final env = profileEnv();
      env.api.overview = makeOverview(
        eras: const [
          EraAverage(eraId: 'ancient', averageRoundScore: 5000, rounds: 5),
        ],
      );
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.textContaining('Farklı dönemlerden'), findsOneWidget);
      expect(find.textContaining('En güçlü dönemin'), findsNothing);
    });

    testWidgets('an unnamed account shows a neutral name', (tester) async {
      final env = profileEnv();
      env.api.overview = makeOverview(displayName: null);
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.text('Oyuncu'), findsOneWidget);
    });

    testWidgets('empty state: encouragement and a Play button', (tester) async {
      final env = profileEnv();
      env.api.overview = makeOverview(
        gamesPlayed: 0,
        averageScore: null,
        bestScore: null,
        dailyStreak: 0,
        recent: const [],
      );
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.text('Henüz tamamlanmış oyunun yok'), findsOneWidget);
      expect(find.text('Dönemlere göre başarın'), findsNothing);
      await tester.tap(find.text('Oyna').last);
      await env.settle(tester);
      expect(env.path, '/oyna');
    });

    testWidgets('a recent game opens its result', (tester) async {
      final env = profileEnv();
      await env.open(tester, size: const Size(1440, 1000));
      await tester.tap(find.text('Günlük oyun'));
      await env.settle(tester);
      expect(env.path, '/oyun/game-daily-1');
    });
  });

  group('layout', () {
    for (final w in [360.0, 400.0, 800.0, 1440.0]) {
      testWidgets('${w.toInt()} px: no overflow', (tester) async {
        final env = profileEnv();
        await env.open(tester, size: Size(w, 1000));
        expect(tester.takeException(), isNull);
        expect(find.text('Oynanan oyun'), findsOneWidget);
        expect(find.text('Hesabımı sil'), findsOneWidget);
      });
    }

    testWidgets('empty state at 360 px: no overflow', (tester) async {
      final env = profileEnv();
      env.api.overview = makeOverview(gamesPlayed: 0, recent: const []);
      await env.open(tester, size: const Size(360, 800));
      expect(tester.takeException(), isNull);
    });
  });

  group('header', () {
    testWidgets('the avatar is filled on the profile page', (tester) async {
      final env = profileEnv();
      await env.open(tester, size: const Size(1440, 1000));
      expect(
        tester.widget<AvatarButton>(find.byType(AvatarButton)).active,
        isTrue,
      );
    });

    testWidgets('the avatar menu has Profile and opens the page', (
      tester,
    ) async {
      final env = PlayEnv(authGateway: permanentGateway());
      await env.open(tester);
      expect(env.path, '/oyna');
      expect(
        tester.widget<AvatarButton>(find.byType(AvatarButton)).active,
        isFalse,
      );
      await tester.tap(find.byType(AvatarButton));
      await tester.pump();
      await tester.tap(find.text('Profil'));
      await env.settle(tester);
      expect(env.path, '/profil');
    });
  });

  group('nickname and avatar (A11.0a)', () {
    const tall = Size(1440, 1700);
    Finder nameField() => find.descendant(
      of: find.byKey(const ValueKey('nickname-field')),
      matching: find.byType(TextField),
    );
    Finder save() => find.byKey(const ValueKey('identity-save'));

    testWidgets('a valid name is cleaned, checked and saved', (tester) async {
      final env = profileEnv();
      await env.open(tester, size: tall);
      await openIdentity(tester, env);
      await tester.enterText(nameField(), '  Grace   Hopper ');
      await env.settle(tester);
      await tester.pump(const Duration(milliseconds: 450));
      await env.settle(tester);
      expect(env.api.checkCalls, ['  Grace   Hopper ']);
      expect(find.text('Bu ad kullanılabilir.'), findsOneWidget);
      await tester.tap(save());
      await env.settle(tester);
      expect(env.api.setProfileCalls, [(name: 'Grace Hopper', avatar: null)]);
      expect(find.text('Kaydedildi.'), findsOneWidget);
      expect(find.text('Grace Hopper'), findsWidgets);
    });

    testWidgets('format problems are refused before any request', (
      tester,
    ) async {
      final env = profileEnv();
      await env.open(tester, size: tall);
      await openIdentity(tester, env);
      for (final (input, message) in [
        ('Ab', 'En az 3 karakter olmalı.'),
        ('a' * 21, 'En çok 20 karakter olabilir.'),
        ('1234', 'En az bir harf içermeli.'),
        ('René', 'Yalnız harf, rakam, boşluk ve _ . - kullanılabilir.'),
      ]) {
        await tester.enterText(nameField(), input);
        await tester.pump(const Duration(milliseconds: 450));
        await env.settle(tester);
        expect(find.text(message), findsOneWidget, reason: input);
        expect(tester.widget<AppButton>(save()).onPressed, isNull);
      }
      expect(env.api.checkCalls, isEmpty);
      expect(env.api.setProfileCalls, isEmpty);
    });

    testWidgets('a server refusal on save shows its message', (tester) async {
      final env = profileEnv();
      env.api.nameError = const NicknameTaken();
      await env.open(tester, size: tall);
      await openIdentity(tester, env);
      await tester.enterText(nameField(), 'Grace Hopper');
      await tester.pump(const Duration(milliseconds: 450));
      await env.settle(tester);
      await tester.tap(save());
      await env.settle(tester);
      expect(
        find.text('Bu ad başka bir oyuncuda. Başka bir ad dene.'),
        findsOneWidget,
      );
      expect(find.text('Kaydedildi.'), findsNothing);
    });

    testWidgets('editing clears the old message', (tester) async {
      final env = profileEnv();
      await env.open(tester, size: tall);
      await openIdentity(tester, env);
      await tester.enterText(nameField(), 'Ab');
      await env.settle(tester);
      expect(find.text('En az 3 karakter olmalı.'), findsOneWidget);
      await tester.enterText(nameField(), 'Abc');
      await tester.pump(const Duration(milliseconds: 450));
      await env.settle(tester);
      expect(find.text('En az 3 karakter olmalı.'), findsNothing);
    });

    testWidgets('only the avatar goes when only the avatar changed', (
      tester,
    ) async {
      final env = profileEnv();
      await env.open(tester, size: tall);
      await openIdentity(tester, env);
      expect(tester.widget<AppButton>(save()).onPressed, isNull);
      final seven = find.byKey(const ValueKey('avatar-choice-7'));
      await tester.ensureVisible(seven);
      await tester.tap(seven);
      await env.settle(tester);
      await tester.tap(save());
      await env.settle(tester);
      expect(env.api.setProfileCalls, [(name: null, avatar: 7)]);
      expect(env.api.checkCalls, isEmpty);
      expect(
        tester.widget<AvatarImage>(find.byType(AvatarImage).first).avatarId,
        7,
      );
    });

    testWidgets('the change-rights line follows the server', (tester) async {
      final env = profileEnv();
      env.api.overview = makeOverview(changesLeft: 2);
      await env.open(tester, size: tall);
      await openIdentity(tester, env);
      expect(
        find.text('Takma adını 30 gün içinde 2 kez daha değiştirebilirsin.'),
        findsOneWidget,
      );
    });

    testWidgets('no changes left: the next date is shown', (tester) async {
      final env = profileEnv();
      env.api.overview = makeOverview(
        changesLeft: 0,
        nextChangeAt: DateTime.utc(2026, 12, 20, 12),
      );
      await env.open(tester, size: tall);
      await openIdentity(tester, env);
      expect(
        find.textContaining('tarihinden sonra yeniden değiştirebilirsin'),
        findsOneWidget,
      );
    });
  });

  group('language', () {
    testWidgets('choosing English is applied, stored and sent to the profile', (
      tester,
    ) async {
      final env = profileEnv();
      await env.open(tester, size: const Size(1440, 1000));
      expect(containerOf(tester).read(localeProvider).languageCode, 'tr');
      // A12.1: the taller text pushes the setting below the fold.
      await tester.ensureVisible(find.text('English'));
      await tester.pump();
      await tester.tap(find.text('English'));
      await env.settle(tester);
      expect(containerOf(tester).read(localeProvider).languageCode, 'en');
      expect(env.api.savedLocales, ['en']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LocaleController.key), 'en');
    });

    test(
      'a stored choice comes back and a bad value falls back to Turkish',
      () async {
        SharedPreferences.setMockInitialValues({LocaleController.key: 'en'});
        var c = ProviderContainer();
        addTearDown(c.dispose);
        c.read(localeProvider);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(c.read(localeProvider).languageCode, 'en');

        SharedPreferences.setMockInitialValues({LocaleController.key: 'xx'});
        c = ProviderContainer();
        addTearDown(c.dispose);
        c.read(localeProvider);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(c.read(localeProvider).languageCode, 'tr');
      },
    );
  });

  group('A12.4c touches', () {
    for (final (size, columns) in const [
      (Size(1536, 730), 6),
      (Size(390, 844), 4),
      (Size(360, 740), 4),
    ]) {
      testWidgets('avatar dialog at ${size.width.toInt()}: rows of $columns '
          'fill the width', (tester) async {
        final env = profileEnv();
        await env.open(tester, size: size);
        await tester.ensureVisible(find.byKey(const ValueKey('edit-identity')));
        await openIdentity(tester, env);
        final items = [
          for (var id = 1; id <= 12; id++)
            tester.getRect(find.byKey(ValueKey('avatar-choice-$id'))),
        ];
        final rows = <double, int>{};
        for (final r in items) {
          rows.update(r.top, (n) => n + 1, ifAbsent: () => 1);
          expect(r.width, greaterThanOrEqualTo(44));
          expect(r.height, moreOrLessEquals(r.width, epsilon: 0.1));
        }
        expect(rows.values, everyElement(columns));
        expect(rows.length, 12 ~/ columns);
        // As wide as the button under it.
        final save = tester.getRect(
          find.byKey(const ValueKey('identity-save')),
        );
        expect(items.first.left, moreOrLessEquals(save.left, epsilon: 0.5));
        expect(
          items[columns - 1].right,
          moreOrLessEquals(save.right, epsilon: 0.5),
        );
      });
    }

    for (final size in const [Size(1920, 910), Size(1536, 730)]) {
      testWidgets('settings at ${size.width.toInt()}: buttons at most 72 px, '
          'equal gaps', (tester) async {
        final env = profileEnv();
        await env.open(tester, size: size);
        final rects = [
          for (final b in ['Verilerimi indir', 'Çıkış yap', 'Hesabımı sil'])
            tester.getRect(find.widgetWithText(AppButton, b)),
        ];
        for (final r in rects) {
          expect(r.height, inInclusiveRange(52, 72));
        }
        final gap = rects[1].top - rects[0].bottom;
        expect(gap, greaterThanOrEqualTo(10));
        expect(
          rects[2].top - rects[1].bottom,
          moreOrLessEquals(gap, epsilon: 0.5),
        );
        expect(
          tester.getRect(find.byType(LegalLinks)).top - rects[2].bottom,
          moreOrLessEquals(gap, epsilon: 0.5),
        );
      });
    }
  });

  group('data download', () {
    testWidgets('saves a JSON file named with today\'s date', (tester) async {
      final env = profileEnv();
      await env.open(tester, size: const Size(1440, 1700));
      await tester.tap(find.text('Verilerimi indir'));
      await env.settle(tester);
      expect(env.share.files, hasLength(1));
      final f = env.share.files.single;
      expect(f.name, 'pastpin-verilerim-2026-11-17.json');
      expect(f.mime, 'application/json');
      expect(jsonDecode(utf8.decode(f.bytes)), env.api.exportData);
      expect(find.text('Verilerin indirildi.'), findsOneWidget);
    });

    testWidgets('a failing save and a failing request show a message', (
      tester,
    ) async {
      final env = profileEnv();
      env.share.saveFails = true;
      await env.open(tester, size: const Size(1440, 1700));
      await tester.tap(find.text('Verilerimi indir'));
      await env.settle(tester);
      expect(find.text('Dosya indirilemedi. Tekrar dene.'), findsOneWidget);

      env.share.saveFails = false;
      env.api.exportError = const NetworkError();
      await tester.tap(find.text('Verilerimi indir'));
      await env.settle(tester);
      expect(find.text('Dosya indirilemedi. Tekrar dene.'), findsNothing);
      expect(env.share.files, isEmpty);
    });
  });

  group('account deletion', () {
    Future<void> openDialog(WidgetTester tester, PlayEnv env) async {
      await env.open(tester, size: const Size(1440, 1700));
      await tester.tap(find.text('Hesabımı sil'));
      await env.settle(tester);
    }

    testWidgets('the dialog says what is deleted; the button needs the word', (
      tester,
    ) async {
      final env = profileEnv();
      await openDialog(tester, env);
      expect(find.text('Hesabını silmek üzeresin'), findsOneWidget);
      expect(find.textContaining('geri alınamaz'), findsOneWidget);
      expect(
        find.text('Tüm oyunların, turların ve tahminlerin'),
        findsOneWidget,
      );
      expect(find.text('Onaylamak için aşağıya SİL yaz.'), findsOneWidget);
      expect(buttonLabelled(tester, 'Hesabı sil').onPressed, isNull);

      for (final wrong in ['', 'x', 'silx', 'delete', 'S']) {
        await tester.enterText(dialogField(), wrong);
        await tester.pump();
        expect(
          buttonLabelled(tester, 'Hesabı sil').onPressed,
          isNull,
          reason: wrong,
        );
      }
      for (final good in ['SİL', 'sil', 'SIL', ' Sil ']) {
        await tester.enterText(dialogField(), good);
        await tester.pump();
        expect(
          buttonLabelled(tester, 'Hesabı sil').onPressed,
          isNotNull,
          reason: good,
        );
      }
      expect(env.api.deleteCalls, 0);
    });

    testWidgets('English users type DELETE', (tester) async {
      final env = profileEnv(locale: const Locale('en'));
      await env.open(tester, size: const Size(1440, 1700));
      await tester.tap(find.text('Delete my account'));
      await env.settle(tester);
      expect(find.text('To confirm, type DELETE below.'), findsOneWidget);
      await tester.enterText(dialogField(), 'delete');
      await tester.pump();
      expect(buttonLabelled(tester, 'Delete account').onPressed, isNotNull);
    });

    testWidgets('cancel closes the dialog without a request', (tester) async {
      final env = profileEnv();
      await openDialog(tester, env);
      await tester.tap(find.text('Vazgeç'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DeleteAccountDialog), findsNothing);
      expect(env.api.deleteCalls, 0);
      expect(env.path, '/profil');
    });

    testWidgets('success: signs out, new guest session, play page, notice', (
      tester,
    ) async {
      final gw = permanentGateway();
      final env = profileEnv(gateway: gw);
      await openDialog(tester, env);
      await tester.enterText(dialogField(), 'SİL');
      await tester.pump();
      await tester.tap(find.text('Hesabı sil'));
      await env.settle(tester);
      expect(env.api.deleteCalls, 1);
      expect(gw.calls, containsAllInOrder(['signOut', 'signInAnonymously']));
      expect(gw.isAnonymous, isTrue);
      expect(env.path, '/oyna');
      expect(find.text('Hesabın silindi.'), findsOneWidget);
    });

    testWidgets('no double submit while the request is open', (tester) async {
      final env = profileEnv();
      env.api.deleteGate = Completer<void>();
      await openDialog(tester, env);
      await tester.enterText(dialogField(), 'SİL');
      await tester.pump();
      await tester.tap(find.text('Hesabı sil'));
      await tester.pump();
      expect(find.text('Siliniyor…'), findsOneWidget);
      expect(buttonLabelled(tester, 'Siliniyor…').onPressed, isNull);
      await tester.tap(find.text('Siliniyor…'), warnIfMissed: false);
      await tester.pump();
      expect(env.api.deleteCalls, 1);
      env.api.deleteGate!.complete();
      await env.settle(tester);
    });

    testWidgets('reauth_required leads to the re-authentication login', (
      tester,
    ) async {
      final env = profileEnv();
      env.api.deleteError = const ReauthRequired();
      await openDialog(tester, env);
      await tester.enterText(dialogField(), 'SİL');
      await tester.pump();
      await tester.tap(find.text('Hesabı sil'));
      await env.settle(tester);
      expect(find.text('Güvenlik için tekrar giriş yap'), findsWidgets);
      expect(env.path, '/profil');
      await tester.tap(
        find.widgetWithText(AppButton, 'Güvenlik için tekrar giriş yap'),
      );
      await env.settle(tester);
      expect(env.path, '/giris');
      final q = env.router.routerDelegate.currentConfiguration.uri;
      expect(q.queryParameters, {'donus': '/profil', 'dogrula': '1'});
      // Nothing was deleted and nothing starts by itself afterwards.
      expect(env.api.deleteCalls, 1);
    });

    testWidgets('an admin account gets an explanation and stays', (
      tester,
    ) async {
      final gw = permanentGateway();
      final env = profileEnv(gateway: gw);
      env.api.deleteError = const AdminAccount();
      await openDialog(tester, env);
      await tester.enterText(dialogField(), 'SİL');
      await tester.pump();
      await tester.tap(find.text('Hesabı sil'));
      await env.settle(tester);
      expect(find.textContaining('Yönetici hesapları'), findsOneWidget);
      expect(env.path, '/profil');
      expect(gw.calls, isNot(contains('signOut')));
    });

    testWidgets('a network error keeps the dialog and the account', (
      tester,
    ) async {
      final gw = permanentGateway();
      final env = profileEnv(gateway: gw);
      env.api.deleteError = const NetworkError();
      await openDialog(tester, env);
      await tester.enterText(dialogField(), 'SİL');
      await tester.pump();
      await tester.tap(find.text('Hesabı sil'));
      await env.settle(tester);
      expect(find.byType(DeleteAccountDialog), findsOneWidget);
      expect(gw.calls, isNot(contains('signOut')));
    });
  });

  group('sign out', () {
    testWidgets('"Çıkış yap" signs out to a new guest', (tester) async {
      final gw = permanentGateway();
      final env = profileEnv(gateway: gw);
      await env.open(tester, size: const Size(1440, 1000));
      await tester.ensureVisible(find.widgetWithText(AppButton, 'Çıkış yap'));
      await tester.tap(find.widgetWithText(AppButton, 'Çıkış yap'));
      await env.settle(tester);
      expect(gw.calls, ['signOut', 'signInAnonymously']);
      expect(env.path, '/oyna');
    });
  });

  // Sentry (canlı): "Using ref when a widget … has been unmounted" on
  // /profil. Every action below waits on a gate while the page is left;
  // finishing afterwards must not throw.
  group('leaving while an action waits (no unmounted ref)', () {
    const tall = Size(1440, 1700);

    testWidgets('profile load: leave before the overview arrives', (
      tester,
    ) async {
      final env = profileEnv();
      env.api.overviewGate = Completer<void>();
      await env.open(tester);
      env.router.go(AppRoutes.play);
      await env.settle(tester);
      env.api.overviewGate!.complete();
      await env.settle(tester);
      expect(tester.takeException(), isNull);
      expect(env.path, '/oyna');
    });

    testWidgets('"Verilerimi indir": leave while the export runs', (
      tester,
    ) async {
      final env = profileEnv();
      await env.open(tester, size: tall);
      env.api.exportGate = Completer<void>();
      await tester.ensureVisible(find.text('Verilerimi indir'));
      await tester.tap(find.text('Verilerimi indir'));
      await env.settle(tester);
      expect(env.api.calls, contains('exportMyData'));
      env.router.go(AppRoutes.play);
      await env.settle(tester);
      env.api.exportGate!.complete();
      await env.settle(tester);
      expect(tester.takeException(), isNull);
      expect(env.path, '/oyna');
    });

    testWidgets('"Çıkış yap" on the page: leave while the new guest session '
        'is slow; sign-out still finishes on /oyna', (tester) async {
      final gw = permanentGateway()..anonymousGate = Completer<void>();
      final env = profileEnv(gateway: gw);
      await env.open(tester, size: tall);
      final button = find.widgetWithText(AppButton, 'Çıkış yap');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await env.settle(tester);
      env.router.go(AppRoutes.play);
      await env.settle(tester);
      gw.anonymousGate!.complete();
      await env.settle(tester);
      expect(tester.takeException(), isNull);
      expect(gw.calls, ['signOut', 'signInAnonymously']);
      expect(gw.isAnonymous, isTrue);
      expect(env.path, '/oyna');
    });

    testWidgets('account deletion: the controller is disposed while the '
        'server call runs; sign-out, new session and notice still happen', (
      tester,
    ) async {
      final gw = permanentGateway();
      final env = PlayEnv(authGateway: gw);
      await env.open(tester);
      final c = containerOf(tester);
      final sub = c.listen(profileControllerProvider, (_, _) {});
      env.api.deleteGate = Completer<void>();
      bool? done;
      c
          .read(profileControllerProvider.notifier)
          .deleteAccount()
          .then((v) => done = v);
      await tester.pump();
      sub.close();
      await env.settle(tester);
      env.api.deleteGate!.complete();
      await env.settle(tester);
      expect(tester.takeException(), isNull);
      expect(done, isTrue);
      expect(gw.calls, ['signOut', 'signInAnonymously']);
      expect(find.text('Hesabın silindi.'), findsOneWidget);
    });

    testWidgets('nickname "Kaydet": leave while the save runs', (tester) async {
      final env = profileEnv();
      await env.open(tester, size: tall);
      await openIdentity(tester, env);
      final field = find.descendant(
        of: find.byKey(const ValueKey('nickname-field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, 'Grace Hopper');
      await tester.pump(const Duration(milliseconds: 450));
      await env.settle(tester);
      env.api.setProfileGate = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('identity-save')));
      await env.settle(tester);
      env.router.go(AppRoutes.play);
      await env.settle(tester);
      env.api.setProfileGate!.complete();
      await env.settle(tester);
      expect(tester.takeException(), isNull);
      expect(env.api.setProfileCalls, hasLength(1));
      expect(env.path, '/oyna');
    });
  });
}
