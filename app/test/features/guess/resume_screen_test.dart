import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/place_year_text.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/resume_models.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts, precacheImages;
import '../../helpers/tap_target_audit.dart';
import '../game_over/game_over_test_env.dart' show FakeShareActions;
import 'guess_test_app.dart';

const _longStory =
    'Galata Köprüsü 1875 yılında Haliç üzerinde açıldı. Köprünün iki katı '
    'vardı; alt katında dükkânlar ve kahvehaneler sıralanıyordu. Vapurlar '
    'köprünün altından geçebilsin diye orta bölümü açılabiliyordu. Yüzyılın '
    'sonunda köprü kentin en kalabalık yeri olmuştu ve her gün on binlerce '
    'kişi karşıya geçiyordu. Bu fotoğraf o yılların sabah kalabalığını '
    'gösteriyor; arkada Yeni Cami ve Eminönü iskelesi seçiliyor.';

RoundStory _story({
  String tr = _longStory,
  String? en = 'The Galata Bridge opened over the Golden Horn in 1875.',
  String? url = 'https://example.org/galata',
}) => RoundStory(tr: tr, en: en, sourceUrl: url);

GuessResult _result({RoundStory? story, bool allHints = true}) => makeResult(
  hintPenalty: 0,
  allHints: allHints ? [hintCard(1), hintCard(2), hintCard(3)] : const [],
  story: story,
);

void _resumeWith(GuessTestEnv env, GuessResult result) {
  env.api.resumes.add(
    ResumeResult(
      game: result.game,
      round: makeRound(deadline: t0.add(const Duration(seconds: 60))),
      result: result,
    ),
  );
}

/// Plays the result sequence to its end. The photo is decoded for real first:
/// the fake clock never waits for the decoder, and the light band of a frame
/// without its photo (FilmWaitSweep) repeats for ever, so pumpAndSettle would
/// only end when an earlier test had left the photo in the image cache.
Future<void> _finish(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await precacheImages(tester);
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(milliseconds: 50));
}

/// Largest scroll extent of any scrollable on the page (0 = nothing scrolls).
double _pageScroll(WidgetTester tester) {
  var most = 0.0;
  for (final e in find.byType(Scrollable).evaluate()) {
    final s = (e as StatefulElement).state as ScrollableState;
    if (s.position.axis != Axis.vertical) continue;
    if (s.position.maxScrollExtent > most) most = s.position.maxScrollExtent;
  }
  return most;
}

String _title(WidgetTester tester) {
  final w = tester.widget<PlaceYearText>(
    find.byKey(const ValueKey('answer-title')),
  );
  return PlaceYearText.plain(w.place, w.years);
}

String _roundScore(WidgetTester tester) => tester
    .widget<FlapNumber>(find.byKey(const ValueKey('round-score-flaps')))
    .text;

Future<void> _openStory(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('story-read-more')));
  await tester.pumpAndSettle();
}

void main() {
  group('reload (desktop)', () {
    testWidgets('guess -> reload -> the same result screen', (tester) async {
      // the page before the reload
      final before = GuessTestEnv();
      before.api.startRounds.add(
        makeStart(makeRound(deadline: t0.add(const Duration(seconds: 60)))),
      );
      await before.pump(tester);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      final submitted = _result(story: _story());
      before.api.guessResults.add(submitted);
      await tester.tap(buttonLabeled('Tahmin et'));
      await _finish(tester);
      final titleBefore = _title(tester);
      final scoreBefore = _roundScore(tester);
      expect(find.byKey(const ValueKey('answer-story')), findsOneWidget);

      // the reloaded page: a fresh app, the server returns the closed round
      await tester.pumpWidget(const SizedBox());
      final after = GuessTestEnv();
      _resumeWith(after, submitted);
      await after.pump(tester);
      await _finish(tester);

      expect(_title(tester), titleBefore);
      expect(_roundScore(tester), scoreBefore);
      expect(find.byKey(const ValueKey('answer-story')), findsOneWidget);
      expect(buttonLabeled('Sonraki tur'), findsOneWidget);
      expect(after.api.calls, ['getGameMeta', 'resumeGame']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reload without a guess: the round goes on, no answer', (
      tester,
    ) async {
      final env = GuessTestEnv();
      env.api.resumes.add(
        ResumeOpen(
          makeStart(
            makeRound(
              deadline: t0.add(const Duration(seconds: 60)),
              serverNow: t0.add(const Duration(seconds: 20)),
            ),
          ),
        ),
      );
      await env.pump(tester);
      expect(buttonLabeled('Tahmin et'), findsOneWidget);
      expect(find.byKey(const ValueKey('answer-card')), findsNothing);
      expect(find.byKey(const ValueKey('answer-hints-button')), findsNothing);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const ValueKey('time-chip')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '0:40',
      );
      expect(env.api.calls, isNot(contains('startRound')));
    });
  });

  group('all hints and the story (desktop)', () {
    testWidgets('every hint card of the closed round, also unrevealed ones', (
      tester,
    ) async {
      final env = GuessTestEnv();
      _resumeWith(env, _result());
      await env.pump(tester);
      await _finish(tester);
      expect(find.text('Başlık 1'), findsNothing, reason: 'panel closed');
      await tester.tap(find.byKey(const ValueKey('answer-hints-button')));
      await tester.pump();
      for (final n in [1, 2, 3]) {
        expect(find.text('Başlık $n'), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('answer-story')), findsNothing);
      expect(find.byKey(const ValueKey('story-read-more')), findsNothing);
    });

    testWidgets('an older server (no hints in the result): revealed hints', (
      tester,
    ) async {
      final env = GuessTestEnv();
      env.api.resumes.add(
        ResumeResult(
          game: makeGame(total: 7000, played: 1),
          round: makeRound(hints: [hintCard(2)]),
          result: _result(allHints: false),
        ),
      );
      await env.pump(tester);
      await _finish(tester);
      await tester.tap(find.byKey(const ValueKey('answer-hints-button')));
      await tester.pump();
      expect(find.text('Başlık 2'), findsOneWidget);
      expect(find.text('Başlık 1'), findsNothing);
    });

    testWidgets('story: plain text preview, "Devamını oku" dialog, Esc, '
        'focus returns', (tester) async {
      final env = GuessTestEnv(share: FakeShareActions());
      final markup = _story(
        tr: '<b>Kalın değil</b> *yıldız* [bağlantı](x) $_longStory',
      );
      _resumeWith(env, _result(story: markup));
      await env.pump(tester);
      await _finish(tester);

      final text = tester.widget<Text>(
        find.byKey(const ValueKey('answer-story')),
      );
      expect(text.data, startsWith('<b>Kalın değil</b> *yıldız*'));
      expect(text.maxLines, 2);

      // keyboard: focus the link, open with Enter
      final more = find.byKey(const ValueKey('story-read-more'));
      Focus.of(
        tester.element(find.descendant(of: more, matching: find.byType(Text))),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('story-dialog')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('story-dialog-text')))
            .data,
        markup.tr,
      );
      expect(find.byKey(const ValueKey('story-dialog-source')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('story-dialog')), findsNothing);
      final focused = FocusManager.instance.primaryFocus?.context;
      expect(focused, isNotNull);
      final link = tester.element(more);
      var inside = identical(focused, link);
      focused!.visitAncestorElements((e) {
        if (identical(e, link)) inside = true;
        return !inside;
      });
      expect(inside, isTrue, reason: 'focus is back on "Devamını oku"');
    });

    testWidgets('"Kaynak" in the dialog opens the story source', (
      tester,
    ) async {
      final share = FakeShareActions();
      final env = GuessTestEnv(share: share);
      _resumeWith(env, _result(story: _story()));
      await env.pump(tester);
      await _finish(tester);
      await _openStory(tester);
      await tester.tap(find.byKey(const ValueKey('story-dialog-source')));
      await tester.pump();
      expect(share.opened, [Uri.parse('https://example.org/galata')]);
    });

    testWidgets('no source link for a missing or non-http(s) source', (
      tester,
    ) async {
      for (final url in [null, 'javascript:alert(1)', 'ftp://example.org']) {
        final env = GuessTestEnv(share: FakeShareActions());
        _resumeWith(
          env,
          _result(
            story: _story(tr: 'Kısa hikâye.', url: url),
          ),
        );
        await tester.pumpWidget(const SizedBox());
        await env.pump(tester);
        await _finish(tester);
        await _openStory(tester);
        expect(find.byKey(const ValueKey('story-dialog')), findsOneWidget);
        expect(find.byKey(const ValueKey('story-dialog-source')), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('English: the English story; empty English -> Turkish', (
      tester,
    ) async {
      final env = GuessTestEnv(locale: const Locale('en'));
      _resumeWith(env, _result(story: _story()));
      await env.pump(tester);
      await _finish(tester);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-story'))).data,
        'The Galata Bridge opened over the Golden Horn in 1875.',
      );

      await tester.pumpWidget(const SizedBox());
      final env2 = GuessTestEnv(locale: const Locale('en'));
      _resumeWith(
        env2,
        _result(
          story: _story(tr: 'Yalnız Türkçe.', en: '  '),
        ),
      );
      await env2.pump(tester);
      await _finish(tester);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-story'))).data,
        'Yalnız Türkçe.',
      );
    });
  });

  group('no page scroll with hints + story', () {
    for (final size in const [
      Size(1920, 910),
      Size(1440, 900),
      Size(1440, 800),
      Size(1366, 650),
      Size(1024, 768),
      Size(900, 500),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}', (
        tester,
      ) async {
        await loadGoldenFonts();
        final env = GuessTestEnv();
        _resumeWith(env, _result(story: _story()));
        await env.pump(tester, size: size);
        await _finish(tester);
        expect(tester.takeException(), isNull);
        expect(_pageScroll(tester), 0, reason: 'page must not scroll');
        final card = tester.getRect(find.byKey(const ValueKey('answer-card')));
        final photo = tester.getRect(find.byKey(const ValueKey('photo-frame')));
        expect(card.bottom, lessThanOrEqualTo(photo.bottom + 0.5));
        expect(card.top, greaterThanOrEqualTo(photo.top - 0.5));
        final next = tester.getRect(buttonLabeled('Sonraki tur'));
        expect(next.bottom, lessThanOrEqualTo(size.height));
        // The hints panel opens over the photo and fits too.
        await tester.tap(find.byKey(const ValueKey('answer-hints-button')));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('phone result with the story', () {
    for (final size in const [
      Size(360, 640),
      Size(360, 740),
      Size(390, 844),
      Size(768, 1024),
      Size(844, 390),
      Size(932, 430),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: "Hikâye" '
          'opens the story, no overflow, 44 px targets', (tester) async {
        await loadGoldenFonts();
        final handle = tester.ensureSemantics();
        final env = GuessTestEnv(share: FakeShareActions());
        _resumeWith(env, _result(story: _story()));
        await env.pump(tester, size: size);
        await _finish(tester);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('answer-card')), findsOneWidget);
        expect(smallTapTargets(tester), isEmpty);
        await tester.tap(find.bySemanticsLabel(RegExp('^Hikâye')).first);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('story-dialog-text')))
              .data,
          _longStory,
        );
        handle.dispose();
      });
    }

    testWidgets('without a story the hints sheet lists every card', (
      tester,
    ) async {
      final env = GuessTestEnv();
      _resumeWith(env, _result());
      await env.pump(tester, size: const Size(390, 844));
      await _finish(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^İpuçları')));
      await tester.pumpAndSettle();
      for (final n in [1, 2, 3]) {
        expect(find.text('Başlık $n'), findsOneWidget);
      }
    });
  });
}
