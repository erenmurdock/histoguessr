import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

import 'app/app_router.dart';
import 'core/layout/safe_insets.dart';
import 'core/locale/locale_controller.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/captcha_challenge_announcer.dart';
import 'dev/api/api_bootstrap.dart';
import 'dev/gallery/gallery_page.dart';
import 'dev/map/map_page.dart';
import 'dev/storage/storage_check_page.dart';
import 'dev/year/year_slider_page.dart';
import 'l10n/app_localizations.dart';

/// `--dart-define=DEV_PAGE=storage` opens the R2 check page, `DEV_PAGE=year`
/// the year slider page, `DEV_PAGE=map` the map trial page, `DEV_PAGE=api`
/// the Supabase API check page (dev only).
const String _devPage = String.fromEnvironment('DEV_PAGE');

void main() {
  // /oyun/<id> must open straight from the address bar (no #/ prefix).
  usePathUrlStrategy();
  runApp(const ProviderScope(child: HistoGuessrApp()));
}

class HistoGuessrApp extends ConsumerStatefulWidget {
  const HistoGuessrApp({super.key});

  @override
  ConsumerState<HistoGuessrApp> createState() => _HistoGuessrAppState();
}

class _HistoGuessrAppState extends ConsumerState<HistoGuessrApp> {
  Locale _locale = const Locale('tr');
  late final GoRouter _router = buildRouter(
    home: (_) => _home(),
    // No DEV_PAGE: the site opens on the play screen (home page: A9.2).
    redirectHomeToPlay: _devPage.isEmpty,
  );

  Widget _home() => switch (_devPage) {
    'storage' => const StorageCheckPage(),
    'api' => const ApiBootstrap(),
    'map' => MapPage(onLocaleChanged: (l) => setState(() => _locale = l)),
    'year' => YearSliderPage(
      onLocaleChanged: (l) => setState(() => _locale = l),
    ),
    _ => const GalleryPage(),
  };

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'HistoGuessr',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      // The real site follows the saved language choice (A7.3); the dev
      // pages keep their own switch.
      locale: _devPage.isEmpty ? ref.watch(localeProvider) : _locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: _router,
      builder: (context, child) => SafeInsetsScope(
        child: CaptchaChallengeAnnouncer(
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
