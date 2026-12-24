import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_api.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/dev/api/api_bootstrap.dart';
import 'package:histoguessr/dev/api/api_page.dart';

class _Api implements GameApi {
  final List<int?> createLimits = [];

  @override
  Future<FreeGameCreated> createFreeGame(
    FreeGameFilters filters, {
    int? roundTimeLimitSeconds,
  }) async {
    createLimits.add(roundTimeLimitSeconds);
    return FreeGameCreated(
      gameId: 'game-1234-5678',
      mode: 'free',
      status: 'in_progress',
      roundCount: 5,
      roundTimeLimitSeconds: roundTimeLimitSeconds,
      filters: filters,
      totalScore: 0,
    );
  }

  @override
  Future<FreeGameCount> countFreeGameImages(FreeGameFilters f) async =>
      const FreeGameCount(count: 9, enough: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw const NotEnoughImages();
}

class _Auth implements AuthGateway {
  @override
  String? get currentUserId => 'abcdefgh-1';

  @override
  bool get isAnonymous => true;

  @override
  Future<void> signInAnonymously({String? captchaToken}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  Widget host(Widget child, {_Api? api}) => ProviderScope(
    overrides: [
      gameApiProvider.overrideWithValue(api ?? _Api()),
      authGatewayProvider.overrideWithValue(_Auth()),
    ],
    child: MaterialApp(theme: AppTheme.light, home: child),
  );

  testWidgets('shows the session and a count response', (tester) async {
    await tester.pumpWidget(host(const ApiPage()));
    await tester.pumpAndSettle();
    expect(find.textContaining('abcdefgh'), findsOneWidget);
    await tester.tap(find.text('Sayım'));
    await tester.pumpAndSettle();
    expect(find.textContaining('enough: true'), findsOneWidget);
  });

  testWidgets('shows the error type and code', (tester) async {
    await tester.pumpWidget(host(const ApiPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Günlük başlat'));
    await tester.pumpAndSettle();
    expect(find.textContaining('NotEnoughImages'), findsOneWidget);
    expect(find.textContaining('not_enough_images'), findsOneWidget);
  });

  testWidgets('bootstrap shows a config error and never the page', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ApiBootstrap(init: () async => throw StateError('kötü ayar')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('config-error')), findsOneWidget);
    expect(find.byType(ApiPage), findsNothing);
  });

  testWidgets('selected time limit is passed to create_free_game', (
    tester,
  ) async {
    final api = _Api();
    await tester.pumpWidget(host(const ApiPage(), api: api));
    await tester.pumpAndSettle();

    // Default: untimed.
    await tester.tap(find.text('Serbest oyun oluştur'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('time-limit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('60 sn').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Serbest oyun oluştur'));
    await tester.pumpAndSettle();

    expect(api.createLimits, [null, 60]);
  });
}
