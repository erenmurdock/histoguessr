import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../providers.dart';

/// Root wrapper for the Turnstile widget (A7.1b). The box itself lives in the
/// browser DOM (fixed, bottom centre; see `turnstile_captcha_web.dart`), so
/// this widget only (a) tells the captcha layer the app language and the card
/// title, and (b) announces to screen readers when a challenge appears.
class CaptchaChallengeAnnouncer extends ConsumerWidget {
  const CaptchaChallengeAnnouncer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(captchaUiProvider);
    final l = AppLocalizations.of(context);
    ui
      ..language = Localizations.localeOf(context).languageCode == 'en'
          ? 'en'
          : 'tr'
      ..challengeTitle = l.captchaChallengeTitle;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        Positioned.fill(child: child),
        ValueListenableBuilder<bool>(
          valueListenable: ui.challengeVisible,
          builder: (context, visible, _) => visible
              ? Semantics(
                  key: const ValueKey('captcha-announcement'),
                  liveRegion: true,
                  label: l.captchaChallengeSemantic,
                  child: const SizedBox.shrink(),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
