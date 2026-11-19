import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/mfa_models.dart';
import 'package:histoguessr/core/auth/mfa_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_auth_gateway.dart';

void main() {
  late FakeAuthGateway gw;
  late MfaService service;

  setUp(() {
    gw = FakeAuthGateway(anonymous: false, email: 'admin@example.com');
    service = MfaService(gw);
  });

  group('startEnrollment', () {
    test('enrols a TOTP factor and returns its secret', () async {
      final e = await service.startEnrollment();
      expect(e.factorId, 'factor-1');
      expect(e.uri, startsWith('otpauth://totp/'));
      expect(e.secret, isNotEmpty);
      expect(gw.calls, ['listFactors', 'enrollTotp']);
    });

    test('removes a half-finished (unverified) factor first', () async {
      gw.factors.add(
        const MfaFactorInfo(id: 'old', isTotp: true, isVerified: false),
      );
      await service.startEnrollment();
      expect(gw.calls, ['listFactors', 'unenroll:old', 'enrollTotp']);
      expect(gw.factors.where((f) => f.id == 'old'), isEmpty);
    });

    test('never removes a verified factor', () async {
      gw.factors.add(
        const MfaFactorInfo(id: 'ok', isTotp: true, isVerified: true),
      );
      await service.startEnrollment();
      expect(gw.calls.where((c) => c.startsWith('unenroll')), isEmpty);
      expect(gw.factors.any((f) => f.id == 'ok'), isTrue);
    });

    test('a failure becomes an MfaError, not a raw exception', () async {
      gw.failures['enrollTotp'] = StateError('secret detail');
      await expectLater(
        service.startEnrollment(),
        throwsA(
          isA<MfaError>().having((e) => e.kind, 'kind', MfaErrorKind.unknown),
        ),
      );
    });
  });

  group('verify', () {
    test('accepts the right code', () async {
      final e = await service.startEnrollment();
      await service.verify(e.factorId, '123456');
      expect(gw.totpCodes, ['123456']);
      expect(gw.factors.single.isVerified, isTrue);
    });

    test('a malformed code never reaches the network', () async {
      for (final bad in ['', '12345', '1234567', 'abcdef', '12 345']) {
        await expectLater(
          service.verify('factor-1', bad),
          throwsA(
            isA<MfaError>().having(
              (e) => e.kind,
              'kind',
              MfaErrorKind.invalidCode,
            ),
          ),
        );
      }
      expect(gw.calls.where((c) => c.startsWith('verifyTotp')), isEmpty);
    });

    test('a wrong code is invalidCode without the raw message', () async {
      try {
        await service.verify('factor-1', '000000');
        fail('should throw');
      } on MfaError catch (e) {
        expect(e.kind, MfaErrorKind.invalidCode);
        expect(e.toString(), isNot(contains('secret detail')));
      }
    });
  });

  group('MfaError.from', () {
    MfaErrorKind kind(Object e) => MfaError.from(e).kind;

    test('maps the server codes', () {
      expect(
        kind(
          sb.AuthException(
            'x',
            statusCode: '400',
            code: 'mfa_verification_failed',
          ),
        ),
        MfaErrorKind.invalidCode,
      );
      expect(
        kind(
          sb.AuthException(
            'x',
            statusCode: '400',
            code: 'mfa_challenge_expired',
          ),
        ),
        MfaErrorKind.expired,
      );
      expect(
        kind(
          sb.AuthException(
            'x',
            statusCode: '429',
            code: 'over_request_rate_limit',
          ),
        ),
        MfaErrorKind.rateLimited,
      );
      expect(
        kind(sb.AuthException('x', statusCode: '429')),
        MfaErrorKind.rateLimited,
      );
      expect(
        kind(sb.AuthRetryableFetchException(message: 'x')),
        MfaErrorKind.network,
      );
      expect(kind(TimeoutException('t')), MfaErrorKind.network);
      expect(kind(sb.AuthException('x', code: 'other')), MfaErrorKind.unknown);
      expect(kind(const MfaError(MfaErrorKind.expired)), MfaErrorKind.expired);
    });
  });

  test('secrets are not printed', () {
    const e = MfaEnrollment(
      factorId: 'f1',
      uri: 'otpauth://totp/x?secret=TOPSECRET',
      secret: 'TOPSECRET',
    );
    expect(e.toString(), isNot(contains('TOPSECRET')));
    expect(e.toString(), isNot(contains('otpauth')));
  });

  group('verifiedFactorId', () {
    test('null without a verified TOTP factor, else its id', () async {
      expect(await service.verifiedFactorId(), isNull);
      gw.factors.addAll(const [
        MfaFactorInfo(id: 'u', isTotp: true, isVerified: false),
        MfaFactorInfo(id: 'v', isTotp: true, isVerified: true),
      ]);
      expect(await service.verifiedFactorId(), 'v');
    });
  });
}
