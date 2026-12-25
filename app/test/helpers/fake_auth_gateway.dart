import 'dart:async';

import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/mfa_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// In-memory [AuthGateway] with a call log and scripted failures.
class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({
    String? userId = 'guest-user-0001',
    bool anonymous = true,
    String? email,
    String? name,
  }) {
    if (userId != null) {
      _snap = AuthSnapshot(
        userId: userId,
        isAnonymous: anonymous,
        email: email,
        name: name,
      );
    }
  }

  AuthSnapshot? _snap;
  final _changes = StreamController<AuthSnapshot?>.broadcast();

  /// Calls in order, e.g. `updateEmail:a@b.c`, `signOut:others`.
  final List<String> calls = [];

  /// Captcha tokens received by `signInAnonymously` / `sendEmailOtp`, in order.
  final List<String?> anonymousTokens = [];
  final List<String?> otpTokens = [];

  /// Addresses that already belong to an account (`email_exists`).
  final Set<String> registered = {};

  /// Thrown (once cleared by the test) by the named primitive.
  final Map<String, Object> failures = {};

  /// What a successful exchange turns the session into.
  AuthSnapshot? afterExchange;

  /// When set, `signInAnonymously` waits for it (a slow sign-in).
  Completer<void>? anonymousGate;

  /// When set, `exchangeFromUrl` waits for it (a slow callback).
  Completer<void>? exchangeGate;

  /// When set, `updateEmail` and `sendEmailOtp` wait for it (a slow mail).
  Completer<void>? emailGate;

  /// The only code `verifyEmailCode` accepts.
  String validEmailCode = '123456';

  /// Codes sent to `verifyEmailCode`, in order (not in [calls]).
  final List<String> emailCodes = [];

  /// When set, `verifyEmailCode` waits for it (a slow check).
  Completer<void>? codeGate;

  void _maybeFail(String name) {
    final f = failures[name];
    if (f != null) throw f;
  }

  void set(AuthSnapshot? s) {
    _snap = s;
    _changes.add(s);
  }

  int count(String call) => calls.where((c) => c == call).length;

  @override
  String? get currentUserId => _snap?.userId;

  @override
  bool get isAnonymous => _snap?.isAnonymous ?? false;

  @override
  AuthSnapshot? get snapshot => _snap;

  @override
  Stream<AuthSnapshot?> get snapshotChanges => _changes.stream;

  @override
  Future<void> signInAnonymously({String? captchaToken}) async {
    calls.add('signInAnonymously');
    anonymousTokens.add(captchaToken);
    await anonymousGate?.future;
    _maybeFail('signInAnonymously');
    set(const AuthSnapshot(userId: 'new-guest-0002', isAnonymous: true));
  }

  @override
  Future<void> startGoogleLink(String redirectTo) async {
    calls.add('startGoogleLink');
    _maybeFail('startGoogleLink');
  }

  @override
  Future<void> startGoogleSignIn(String redirectTo) async {
    calls.add('startGoogleSignIn');
    _maybeFail('startGoogleSignIn');
  }

  @override
  Future<void> updateEmail(String email, String redirectTo) async {
    calls.add('updateEmail:$email');
    await emailGate?.future;
    _maybeFail('updateEmail');
    if (registered.contains(email)) {
      throw sb.AuthException(
        'secret detail',
        statusCode: '422',
        code: 'email_exists',
      );
    }
  }

  @override
  Future<void> sendEmailOtp(
    String email,
    String redirectTo, {
    required bool createUser,
    String? captchaToken,
  }) async {
    calls.add('otp:$email:${createUser ? 'create' : 'existing'}');
    otpTokens.add(captchaToken);
    await emailGate?.future;
    _maybeFail('sendEmailOtp');
  }

  @override
  Future<void> verifyEmailCode(
    String email,
    String code, {
    required bool emailChange,
  }) async {
    calls.add('verify:${emailChange ? 'emailChange' : 'email'}:$email');
    emailCodes.add(code);
    await codeGate?.future;
    _maybeFail('verifyEmailCode');
    if (code != validEmailCode) {
      throw sb.AuthException(
        'secret detail $code',
        statusCode: '403',
        code: 'otp_expired',
      );
    }
    // Adding an address keeps the user id; a sign-in opens the account.
    final current = _snap;
    set(
      AuthSnapshot(
        userId: emailChange || (current != null && !current.isAnonymous)
            ? current!.userId
            : 'perm-user-0009',
        isAnonymous: false,
        email: email,
      ),
    );
  }

  @override
  Future<void> exchangeFromUrl(Uri uri) async {
    calls.add('exchange');
    await exchangeGate?.future;
    _maybeFail('exchange');
    final next = afterExchange;
    if (next != null) set(next);
  }

  @override
  Future<void> refreshSession() async {
    calls.add('refresh');
    _maybeFail('refresh');
  }

  @override
  Future<void> signOut({bool others = false}) async {
    calls.add(others ? 'signOut:others' : 'signOut');
    _maybeFail('signOut');
    if (!others) set(null);
  }

  /// Factors returned by `listFactors` (tests edit this list).
  final List<MfaFactorInfo> factors = [];

  /// The only code `verifyTotp` accepts.
  String validTotpCode = '123456';

  /// Codes sent to `verifyTotp`, in order.
  final List<String> totpCodes = [];

  /// When set, `verifyTotp` waits for it (a slow verification).
  Completer<void>? verifyGate;

  int _enrolled = 0;

  @override
  Future<MfaEnrollment> enrollTotp() async {
    calls.add('enrollTotp');
    _maybeFail('enrollTotp');
    _enrolled++;
    final id = 'factor-$_enrolled';
    factors.add(MfaFactorInfo(id: id, isTotp: true, isVerified: false));
    return MfaEnrollment(
      factorId: id,
      uri: 'otpauth://totp/HistoGuessr:admin?secret=JBSWY3DPEHPK3PXP$_enrolled',
      secret: 'JBSWY3DPEHPK3PXP$_enrolled',
    );
  }

  @override
  Future<void> verifyTotp(String factorId, String code) async {
    calls.add('verifyTotp:$factorId');
    totpCodes.add(code);
    await verifyGate?.future;
    _maybeFail('verifyTotp');
    if (code != validTotpCode) {
      throw sb.AuthException(
        'secret detail',
        statusCode: '400',
        code: 'mfa_verification_failed',
      );
    }
    final i = factors.indexWhere((f) => f.id == factorId);
    if (i >= 0) {
      factors[i] = MfaFactorInfo(id: factorId, isTotp: true, isVerified: true);
    }
    final s = _snap;
    if (s != null) set(s);
  }

  @override
  Future<List<MfaFactorInfo>> listFactors() async {
    calls.add('listFactors');
    _maybeFail('listFactors');
    return List.of(factors);
  }

  @override
  Future<void> unenrollFactor(String factorId) async {
    calls.add('unenroll:$factorId');
    _maybeFail('unenroll');
    factors.removeWhere((f) => f.id == factorId);
  }
}
