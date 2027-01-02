import 'dart:io' show WebSocketException;

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/auth/auth_error.dart';
import 'package:histoguessr/core/auth/mfa_service.dart';
import 'package:histoguessr/core/captcha/captcha_provider.dart';
import 'package:histoguessr/core/telemetry/sentry_scrubber.dart';
import 'package:histoguessr/core/upload/upload_error.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show RealtimeSubscribeException, RealtimeSubscribeStatus;

const _uuid = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';
const _key = '0123456789abcdef0123456789abcdef';

void main() {
  group('shouldDrop', () {
    test('expected failures are dropped', () {
      for (final e in <Object>[
        const NotEnoughImages(),
        const HintsDisabled(),
        const NetworkError(),
        const AdminImageError('stale_image', '55000'),
        const ImageUploadError('too_small'),
        const AuthError(AuthErrorKind.unknown),
        const AuthError(AuthErrorKind.invalidCode),
        const MfaError(MfaErrorKind.invalidCode),
        const CaptchaException(CaptchaFailure.timeout),
      ]) {
        expect(shouldDrop(e), isTrue, reason: '$e');
      }
    });

    test('the room bell losing its connection is dropped (A13.7)', () {
      const text = 'wss://x.supabase.co/realtime/v1/websocket?apikey=k';
      for (final e in <Object>[
        const WebSocketException(text),
        const RealtimeSubscribeException(
          RealtimeSubscribeStatus.channelError,
          'room:$_key',
        ),
      ]) {
        expect(shouldDrop(e), isTrue, reason: '$e');
      }
      expect(shouldDrop(Exception('something else')), isFalse);
    });

    test('unexpected failures are kept', () {
      expect(shouldDrop(StateError('x')), isFalse);
      expect(shouldDrop(ApiParseException('round.image', 'object')), isFalse);
      expect(shouldDrop(const ParseError('x')), isFalse);
      expect(shouldDrop(null), isFalse);
    });
  });

  group('maskUrl', () {
    test('drops query and fragment, masks ids', () {
      expect(
        maskUrl('https://x.example/oyun/$_uuid?code=secret#frag'),
        'https://x.example/oyun/:id',
      );
      expect(
        maskUrl('https://x.example/admin/gorsel/$_uuid'),
        'https://x.example/admin/gorsel/:id',
      );
      expect(
        maskUrl('http://localhost:5000/giris/donus?code=abc'),
        'http://localhost:5000/giris/donus',
      );
      expect(maskUrl('/oyun/not-even-a-uuid'), '/oyun/:id');
      expect(
        maskUrl('https://x.example/full/$_key.webp'),
        'https://x.example/full/:id',
      );
    });

    test('fixed admin pages stay readable', () {
      expect(maskUrl('/admin/gorsel/yeni'), '/admin/gorsel/yeni');
      expect(maskUrl('/admin/gorsel/toplu'), '/admin/gorsel/toplu');
      expect(maskUrl('/oyna?x=1'), '/oyna');
    });
  });

  test('the channel and the address of the room bell (A13.7)', () {
    final text = redactText(
      'join room:$_key and realtime:room:$_key failed, '
      'wss://x.supabase.co/realtime/v1/websocket?apikey=sb_publishable_abc&vsn=2',
    );
    expect(text, isNot(contains(_key)));
    expect(text, isNot(contains('sb_publishable_abc')));
    expect(
      maskUrl('wss://x.supabase.co/realtime/v1/websocket?apikey=abc'),
      'wss://x.supabase.co/realtime/v1/websocket',
    );
  });

  test('redactText removes ids, e-mails, tokens and keys', () {
    final out = redactText(
      'game $_uuid user a.b@example.com jwt eyJhbGci.eyJzdWIi.sig '
      'key sb_publishable_abcDEF123 file $_key.webp',
    );
    expect(out, isNot(contains(_uuid)));
    expect(out, isNot(contains('example.com')));
    expect(out, isNot(contains('eyJ')));
    expect(out, isNot(contains('sb_publishable')));
    expect(out, isNot(contains(_key)));
  });

  group('scrubEvent', () {
    SentryEvent dirty() => SentryEvent(
      throwable: StateError('boom'),
      user: SentryUser(id: 'u1', email: 'a@b.co', ipAddress: '1.2.3.4'),
      request: SentryRequest(
        url: 'https://x.example/oyun/$_uuid?token=abc',
        queryString: 'token=abc',
        cookies: 'sid=1',
        data: {'answer': 'secret'},
        headers: {'authorization': 'Bearer x'},
      ),
      // ignore: deprecated_member_use
      extra: {'story': 'hidden hint', 'answer_year': 1453},
      tags: {'game': _uuid},
      transaction: '/oyun/$_uuid',
      message: SentryMessage('failed for $_uuid'),
      exceptions: [SentryException(type: 'StateError', value: 'bad $_uuid')],
      breadcrumbs: [
        Breadcrumb(category: 'http', data: {'url': 'https://x/rest/v1/rpc'}),
        Breadcrumb(category: 'ui.click', message: 'button Gönder'),
        Breadcrumb(category: 'console', message: 'log'),
        Breadcrumb(
          category: 'navigation',
          data: {'from': '/oyna', 'to': '/oyun/$_uuid?x=1'},
        ),
      ],
    );

    test('removes user, request details and app data', () {
      final e = scrubEvent(dirty())!;
      expect(e.user, isNull);
      // ignore: deprecated_member_use
      expect(e.extra, isNull);
      expect(e.tags, isNull);
      expect(e.request!.url, 'https://x.example/oyun/:id');
      expect(e.request!.cookies, isNull);
      expect(e.request!.queryString, isNull);
      expect(e.request!.data, isNull);
      expect(e.request!.headers, isEmpty);
      expect(e.transaction, '/oyun/:id');
      expect(e.message!.formatted, isNot(contains(_uuid)));
      expect(e.exceptions!.single.value, isNot(contains(_uuid)));
    });

    test('keeps only a masked navigation breadcrumb', () {
      final crumbs = scrubEvent(dirty())!.breadcrumbs!;
      expect(crumbs, hasLength(1));
      expect(crumbs.single.category, 'navigation');
      expect(crumbs.single.data, {'to': '/oyun/:id'});
    });

    test('the serialized event holds no sensitive value', () {
      final json = scrubEvent(dirty())!.toJson().toString();
      for (final bad in [
        _uuid,
        'a@b.co',
        '1.2.3.4',
        'secret',
        'hidden hint',
        'Bearer',
        'token=abc',
        'sid=1',
      ]) {
        expect(json, isNot(contains(bad)), reason: bad);
      }
    });

    test('expected game errors drop the whole event', () {
      expect(
        scrubEvent(SentryEvent(throwable: const NotEnoughImages())),
        isNull,
      );
      expect(scrubEvent(SentryEvent(throwable: const NetworkError())), isNull);
    });

    test('ApiParseException is reported', () {
      expect(
        scrubEvent(SentryEvent(throwable: ApiParseException('a.b', 'object'))),
        isNotNull,
      );
    });
  });

  group('layout assertions (debug builds only)', () {
    SentryEvent overflow() => SentryEvent(
      throwable: FlutterError(
        'A RenderFlex overflowed by 209 pixels on the bottom.',
      ),
      exceptions: [
        SentryException(
          type: 'FlutterError',
          value: 'A RenderFlex overflowed by 209 pixels on the bottom.',
        ),
      ],
    );

    test('are recognised', () {
      expect(isLayoutAssertion(overflow()), isTrue);
      expect(
        isLayoutAssertion(
          SentryEvent(
            exceptions: [
              SentryException(
                type: 'FlutterError',
                value: 'Vertical viewport was given unbounded height.',
              ),
            ],
          ),
        ),
        isTrue,
      );
      expect(
        isLayoutAssertion(SentryEvent(throwable: StateError('x'))),
        isFalse,
      );
      expect(
        isLayoutAssertion(
          SentryEvent(
            throwable: FlutterError('setState() called after dispose'),
          ),
        ),
        isFalse,
      );
    });

    test('a debug build drops them, a release build does not', () {
      final hint = Hint();
      expect(beforeSendFor(debugBuild: true)(overflow(), hint), isNull);
      expect(beforeSendFor(debugBuild: false)(overflow(), hint), isNotNull);
    });

    test('other errors still go through (scrubbed) in a debug build', () {
      final hint = Hint();
      final out = beforeSendFor(debugBuild: true)(
        SentryEvent(throwable: StateError('boom')),
        hint,
      );
      expect(out, isNotNull);
      expect(out!.user, isNull);
    });

    test('expected game errors are dropped in both modes', () {
      final hint = Hint();
      for (final debug in [true, false]) {
        expect(
          beforeSendFor(debugBuild: debug)(
            SentryEvent(throwable: const NotEnoughImages()),
            hint,
          ),
          isNull,
        );
      }
    });
  });
}
