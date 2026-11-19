import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_api.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/providers.dart';

class _Api implements GameApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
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
  test('providers can be overridden with fakes', () async {
    final api = _Api();
    final container = ProviderContainer(
      overrides: [
        gameApiProvider.overrideWithValue(api),
        authGatewayProvider.overrideWithValue(_Auth()),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(gameApiProvider), same(api));
    final s = await container.read(sessionProvider.future);
    expect(s.shortId, 'abcdefgh');
  });
}
