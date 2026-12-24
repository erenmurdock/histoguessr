import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/app/supabase_gate.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/l10n/app_localizations.dart';

import '../features/guess/guess_test_app.dart';
import '../helpers/fake_game_api.dart';

Widget _app(GuessTestEnv env, {required Widget Function(Widget) gate}) {
  final router = buildRouter(
    home: (_) => const Text('home page'),
    gate: gate,
    initialLocation: AppRoutes.game('abc-123'),
  );
  return ProviderScope(
    overrides: [
      ...guessOverrides(api: env.api, clock: env.clock, ticker: env.ticker),
      guessMapBuilderProvider.overrideWithValue(env.probe.build),
      guessImageProviderProvider.overrideWithValue(
        (_) => MemoryImage(fakePhotoBytes),
      ),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    ),
  );
}

void main() {
  testWidgets('/oyun/:gameId opens the guess screen for that game', (
    tester,
  ) async {
    final env = GuessTestEnv();
    env.api.startRounds.add(makeStart(makeRound()));
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app(env, gate: (child) => child));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    expect(find.text('Ne zaman?'), findsOneWidget);
    expect(find.text('home page'), findsNothing);
  });

  testWidgets('missing configuration shows a clear error page', (tester) async {
    final env = GuessTestEnv();
    await tester.pumpWidget(
      _app(
        env,
        gate: (child) => SupabaseGate(
          init: () async => throw StateError('SUPABASE_URL eksik'),
          child: child,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Uygulama yapılandırması eksik'), findsOneWidget);
    expect(find.textContaining('SUPABASE_URL eksik'), findsOneWidget);
    expect(find.text('Ne zaman?'), findsNothing);
  });
}
