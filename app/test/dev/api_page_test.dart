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
  Future<void> signInAnonymously() async {}
}

void main() {
  Widget host(Widget child) => ProviderScope(
    overrides: [
      gameApiProvider.overrideWithValue(_Api()),
      authGatewayProvider.overrideWithValue(_Auth()),
    ],
    child: MaterialApp(theme: AppTheme.dark, home: child),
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
        theme: AppTheme.dark,
        home: ApiBootstrap(init: () async => throw StateError('kötü ayar')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('config-error')), findsOneWidget);
    expect(find.byType(ApiPage), findsNothing);
  });
}
