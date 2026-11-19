import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui' show Color;

import 'package:web/web.dart' as web;

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'captcha_provider.dart';

CaptchaProvider createTurnstileCaptcha(String siteKey, CaptchaUi ui) =>
    TurnstileCaptcha(siteKey, ui);

const String _scriptUrl =
    'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
const Duration _scriptTimeout = Duration(seconds: 10);
const Duration _tokenTimeout = Duration(seconds: 60);

/// Cloudflare Turnstile through a small JS interop layer (no package).
///
/// The widget lives in one fixed `<div>` on `document.body` (bottom centre),
/// outside Flutter's platform views, and is never moved. In the
/// "interaction-only" appearance it is empty and invisible; only when
/// Turnstile asks for a click does the box get a themed card and a title
/// (`before-interactive-callback`), hidden again afterwards. Every [getToken]
/// renders a fresh widget, so a token is never reused; failures retry once.
class TurnstileCaptcha implements CaptchaProvider {
  TurnstileCaptcha(this._siteKey, this._ui);

  final String _siteKey;
  final CaptchaUi _ui;

  Future<void>? _script;
  Future<void> _queue = Future<void>.value();
  web.HTMLDivElement? _host;
  web.HTMLDivElement? _title;
  web.HTMLDivElement? _target;
  JSAny? _widgetId;

  @override
  Future<String?> getToken({required String action}) {
    // One challenge at a time: Turnstile tokens must not interleave.
    final run = _queue.then((_) => _withRetry(action));
    _queue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<String?> _withRetry(String action) async {
    try {
      return await _once(action);
    } on CaptchaException catch (e) {
      if (e.kind == CaptchaFailure.scriptLoad) rethrow;
    }
    return _once(action);
  }

  Future<String> _once(String action) async {
    await _loadScript();
    _ensureHost();
    _removeWidget();
    final done = Completer<String>();
    Timer? timer;

    void finish(String? token, CaptchaFailure? failure) {
      if (done.isCompleted) return;
      timer?.cancel();
      _setChallengeVisible(false);
      if (token != null) {
        done.complete(token);
      } else {
        done.completeError(CaptchaException(failure ?? CaptchaFailure.failed));
      }
    }

    final options = JSObject()
      ..['sitekey'] = _siteKey.toJS
      ..['action'] = action.toJS
      ..['appearance'] = 'interaction-only'.toJS
      ..['theme'] = 'dark'.toJS
      ..['language'] = _ui.language.toJS
      ..['callback'] = ((JSString token) => finish(token.toDart, null)).toJS
      ..['error-callback'] = ((JSAny? _) => finish(
        null,
        CaptchaFailure.failed,
      )).toJS
      ..['expired-callback'] = (() => finish(null, CaptchaFailure.expired)).toJS
      ..['timeout-callback'] = (() => finish(null, CaptchaFailure.timeout)).toJS
      ..['before-interactive-callback'] = (() => _setChallengeVisible(
        true,
      )).toJS
      ..['after-interactive-callback'] = (() => _setChallengeVisible(
        false,
      )).toJS;

    timer = Timer(_tokenTimeout, () => finish(null, CaptchaFailure.timeout));
    try {
      _widgetId = _turnstile.callMethod<JSAny?>(
        'render'.toJS,
        _target!,
        options,
      );
    } on Object {
      timer.cancel();
      throw const CaptchaException(CaptchaFailure.failed);
    }
    try {
      return await done.future;
    } finally {
      // The token is returned once and the widget dropped: no reuse.
      _removeWidget();
    }
  }

  JSObject get _turnstile => globalContext['turnstile'] as JSObject;

  Future<void> _loadScript() async {
    final running = _script ??= _injectScript();
    try {
      await running;
    } on Object {
      _script = null; // let the next attempt inject again
      rethrow;
    }
  }

  Future<void> _injectScript() async {
    if (globalContext.has('turnstile')) return;
    final script = web.document.createElement('script') as web.HTMLScriptElement
      ..src = _scriptUrl
      ..async = true;
    final loaded = Completer<void>();
    script.onload = ((web.Event _) {
      if (!loaded.isCompleted) loaded.complete();
    }).toJS;
    script.onerror = ((web.Event _) {
      if (!loaded.isCompleted) {
        loaded.completeError(const CaptchaException(CaptchaFailure.scriptLoad));
      }
    }).toJS;
    web.document.head!.append(script);
    try {
      await loaded.future.timeout(
        _scriptTimeout,
        onTimeout: () =>
            throw const CaptchaException(CaptchaFailure.scriptLoad),
      );
      if (!globalContext.has('turnstile')) {
        throw const CaptchaException(CaptchaFailure.scriptLoad);
      }
    } on Object {
      script.remove();
      rethrow;
    }
  }

  void _removeWidget() {
    final id = _widgetId;
    _widgetId = null;
    if (id == null) return;
    try {
      _turnstile.callMethod<JSAny?>('remove'.toJS, id);
    } on Object {
      // Already gone.
    }
  }

  void _ensureHost() {
    if (_host != null) return;
    final host = web.document.createElement('div') as web.HTMLDivElement;
    host.style
      ..setProperty('position', 'fixed')
      ..setProperty('bottom', '${AppSpacing.s24}px')
      ..setProperty('left', '50%')
      ..setProperty('transform', 'translateX(-50%)')
      ..setProperty('z-index', '2147483000')
      ..setProperty('max-width', 'calc(100vw - ${AppSpacing.s32}px)')
      ..setProperty('box-sizing', 'border-box');
    final title = web.document.createElement('div') as web.HTMLDivElement;
    title.style
      ..setProperty('display', 'none')
      ..setProperty('color', _css(AppColors.textPrimary))
      ..setProperty('font-family', 'Inter, sans-serif')
      ..setProperty('font-size', '${AppTextStyles.body.fontSize ?? 14}px')
      ..setProperty('font-weight', '600')
      ..setProperty('margin-bottom', '${AppSpacing.s12}px')
      ..setProperty('text-align', 'center');
    final target = web.document.createElement('div') as web.HTMLDivElement;
    host
      ..append(title)
      ..append(target);
    web.document.body!.append(host);
    _host = host;
    _title = title;
    _target = target;
  }

  void _setChallengeVisible(bool visible) {
    final host = _host;
    final title = _title;
    if (host == null || title == null) return;
    if (visible) {
      title.textContent = _ui.challengeTitle;
      title.style.setProperty('display', 'block');
      host.style
        ..setProperty('background', _css(AppColors.surface))
        ..setProperty('border', '1px solid ${_css(AppColors.border)}')
        ..setProperty('border-radius', '${AppRadius.r16}px')
        ..setProperty('padding', '${AppSpacing.s16}px')
        ..setProperty(
          'box-shadow',
          '0 8px 24px ${_css(AppColors.shadow, 0.5)}',
        );
    } else {
      title.style.setProperty('display', 'none');
      for (final p in const [
        'background',
        'border',
        'border-radius',
        'padding',
        'box-shadow',
      ]) {
        host.style.removeProperty(p);
      }
    }
    _ui.challengeVisible.value = visible;
  }
}

String _css(Color c, [double alpha = 1]) =>
    'rgba(${(c.r * 255).round()}, ${(c.g * 255).round()}, '
    '${(c.b * 255).round()}, $alpha)';
