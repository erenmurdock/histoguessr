import 'package:histoguessr/core/captcha/captcha_provider.dart';

/// Hands out `t1, t2, ...` (a new token per call) and records the actions.
class FakeCaptchaProvider implements CaptchaProvider {
  FakeCaptchaProvider({this.failure});

  /// Thrown by every call while set.
  CaptchaException? failure;

  final List<String> actions = [];
  final List<String> issued = [];

  @override
  Future<String?> getToken({required String action}) async {
    actions.add(action);
    final f = failure;
    if (f != null) throw f;
    final token = 't${issued.length + 1}';
    issued.add(token);
    return token;
  }
}
