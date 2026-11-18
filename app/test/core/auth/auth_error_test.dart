import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/auth_error.dart';
import 'package:histoguessr/l10n/app_localizations_en.dart';
import 'package:histoguessr/l10n/app_localizations_tr.dart';
import 'package:histoguessr/l10n/auth_l10n.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

AuthErrorKind kindOf(Object e) => AuthError.from(e).kind;

void main() {
  test('server codes map to kinds', () {
    expect(
      kindOf(sb.AuthException('x', code: 'over_email_send_rate_limit')),
      AuthErrorKind.rateLimited,
    );
    expect(
      kindOf(sb.AuthException('x', statusCode: '429')),
      AuthErrorKind.rateLimited,
    );
    expect(
      kindOf(sb.AuthException('x', code: 'otp_expired')),
      AuthErrorKind.expiredLink,
    );
    expect(
      kindOf(sb.AuthException('x', code: 'flow_state_not_found')),
      AuthErrorKind.wrongBrowser,
    );
    expect(
      kindOf(sb.AuthPKCEGrantCodeExchangeError('no verifier')),
      AuthErrorKind.wrongBrowser,
    );
    expect(
      kindOf(sb.AuthException('x', code: 'manual_linking_disabled')),
      AuthErrorKind.providerUnavailable,
    );
    expect(
      kindOf(sb.AuthException('x', code: 'validation_failed')),
      AuthErrorKind.invalidEmail,
    );
    expect(kindOf(sb.AuthException('x')), AuthErrorKind.unknown);
  });

  test('redirect-URL errors carry the code in either field (swapped)', () {
    // getSessionFromUrl: statusCode = error_code, code = error.
    expect(
      kindOf(
        sb.AuthException(
          'Identity is already linked',
          statusCode: 'identity_already_exists',
          code: 'server_error',
        ),
      ),
      AuthErrorKind.identityConflict,
    );
    expect(
      kindOf(sb.AuthException('denied', code: 'access_denied')),
      AuthErrorKind.cancelled,
    );
  });

  test('network problems', () {
    expect(kindOf(TimeoutException('t')), AuthErrorKind.network);
    expect(
      kindOf(sb.AuthRetryableFetchException(message: 'offline')),
      AuthErrorKind.network,
    );
    expect(kindOf(StateError('x')), AuthErrorKind.unknown);
  });

  test('never carries the raw message (S2/S11)', () {
    final e = AuthError.from(
      sb.AuthException('SECRET-TOKEN eyJhbGci', code: 'whatever'),
    );
    expect(e.toString().contains('SECRET'), isFalse);
    expect(AuthError.from(e), same(e));
  });

  test('every kind has a TR and an EN text, none from the raw error', () {
    final tr = AppLocalizationsTr();
    final en = AppLocalizationsEn();
    for (final kind in AuthErrorKind.values) {
      final a = tr.messageForAuth(AuthError(kind));
      final b = en.messageForAuth(AuthError(kind));
      expect(a, isNotEmpty);
      expect(b, isNotEmpty);
      expect(a, isNot(b), reason: kind.name);
    }
  });
}
