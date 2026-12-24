import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/theme/card_density.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/game_over/game_over_providers.dart';
import 'package:histoguessr/features/game_over/share_actions.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';
import 'package:histoguessr/features/onboarding/onboarding_storage.dart';
import 'package:histoguessr/l10n/app_localizations.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/fake_guess_map.dart';

/// A 1x1 sand-colored PNG: stands in for the photo (scaled by BoxFit.cover).
final Uint8List fakePhotoBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class GuessTestEnv {
  GuessTestEnv({
    this.locale = const Locale('tr'),
    this.realTicker = false,
    this.placeRetries,
    this.share,
    this.photoBytes,
    this.image,
    OnboardingStorage? onboarding,
  }) : onboarding = onboarding ?? FakeOnboardingStorage();

  /// Tour flag store (A11.0b); default: already seen.
  final OnboardingStorage onboarding;

  /// Replaces the outside-world actions (A11.2 story source link).
  final ShareActions? share;

  /// Photo shown instead of the 1x1 stand-in (review images).
  final Uint8List? photoBytes;

  /// Replaces the photo provider altogether (a late photo, A12.3).
  final ImageProvider Function(Uri)? image;

  /// Retries of the result place lookup (null = the tests' default 0).
  final int? placeRetries;

  /// true = the production periodic Timer (driven by `tester.pump`).
  final bool realTicker;

  final FakeGameApi api = FakeGameApi();
  final FakeClock clock = FakeClock(t0);
  final FakeTicker ticker = FakeTicker();
  final FakeMapProbe probe = FakeMapProbe();
  final Locale locale;

  Widget app({CardDensity? density}) => appWith(
    home: GuessScreen(gameId: 'g1', debugDensity: density),
  );

  /// The test app around any [home] page (e.g. a navigator with several
  /// pages).
  Widget appWith({required Widget home}) => ProviderScope(
    overrides: [
      ...guessOverrides(
        api: api,
        clock: clock,
        ticker: realTicker ? null : ticker,
        placeRetries: placeRetries ?? 0,
        onboarding: onboarding,
      ),
      guessMapBuilderProvider.overrideWithValue(probe.build),
      guessImageProviderProvider.overrideWithValue(
        image ?? (_) => MemoryImage(photoBytes ?? fakePhotoBytes),
      ),
      if (share != null) shareActionsProvider.overrideWithValue(share!),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    ),
  );

  /// Opens the screen at [size]; settles the loading futures (no infinite
  /// animations are running once a round is shown).
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1440, 1400),
  }) async {
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app());
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }
}

Finder buttonLabeled(String label) => find.byWidgetPredicate(
  (w) => w is AppButton && w.label == label,
  description: 'AppButton "$label"',
);

bool isEnabled(WidgetTester tester, String label) =>
    tester.widget<AppButton>(buttonLabeled(label)).onPressed != null;
