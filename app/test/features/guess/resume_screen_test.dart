import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/resume_models.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/widgets/answer_caption.dart';
import 'package:histoguessr/core/widgets/story_card.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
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

Future<void> _finish(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(milliseconds: 50));
}

double _pageScroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(Scaffold),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .maxScrollExtent;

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
      String headline() => tester
          .widget<Text>(find.byKey(const ValueKey('answer-headline')))
          .data!;
      String score() =>
          tester.widget<Text>(find.byKey(const ValueKey('round-score'))).data!;
      final headlineBefore = headline();
      final scoreBefore = score();
      expect(find.byType(StoryCard), findsOneWidget);

      // the reloaded page: a fresh app, the server returns the closed round
      await tester.pumpWidget(const SizedBox());
      final after = GuessTestEnv();
      _resumeWith(after, submitted);
      await after.pump(tester);
      await _finish(tester);

      expect(headline(), headlineBefore);
      expect(score(), scoreBefore);
      expect(find.byType(StoryCard), findsOneWidget);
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
      expect(find.text('DOĞRU CEVAP'), findsNothing);
      expect(find.byType(StoryCard), findsNothing);
      expect(find.byType(ResultHintsCard), findsNothing);
      expect(
        tester
            .widget<FlapNumber>(find.byKey(const ValueKey('time-flaps')))
            .text,
        '0:40',
      );
      expect(env.api.calls, isNot(contains('startRound')));
    });
  });

  group('all hints and the story card (desktop)', () {
    testWidgets('every hint card of the closed round, also unrevealed ones', (
      tester,
    ) async {
      final env = GuessTestEnv();
      _resumeWith(env, _result());
      await env.pump(tester);
      await _finish(tester);
      expect(find.byType(ResultHintsCard), findsOneWidget);
      for (final n in [1, 2, 3]) {
        expect(find.text('Başlık $n'), findsOneWidget);
      }
      expect(find.byType(StoryCard), findsNothing, reason: 'no story');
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
      expect(find.text('Başlık 2'), findsOneWidget);
      expect(find.text('Başlık 1'), findsNothing);
    });

    testWidgets('story: plain text preview, "Devamını oku" dialog, Esc, '
        'focus returns', (tester) async {
      final share = FakeShareActions();
      final env = GuessTestEnv(share: share);
      final markup = _story(
        tr: '<b>Kalın değil</b> *yıldız* [bağlantı](x) $_longStory',
      );
      _resumeWith(env, _result(story: markup));
      await env.pump(tester);
      await _finish(tester);

      final text = tester.widget<Text>(
        find.byKey(const ValueKey('story-text')),
      );
      expect(text.data, startsWith('<b>Kalın değil</b> *yıldız*'));
      expect(text.maxLines, 3);
      expect(find.byKey(const ValueKey('story-read-more')), findsOneWidget);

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

    testWidgets('"Kaynak" opens the story source in a new tab', (tester) async {
      final share = FakeShareActions();
      final env = GuessTestEnv(share: share);
      _resumeWith(env, _result(story: _story()));
      await env.pump(tester);
      await _finish(tester);
      await tester.tap(find.byKey(const ValueKey('story-source')));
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
        expect(find.byType(StoryCard), findsOneWidget);
        expect(find.byKey(const ValueKey('story-source')), findsNothing);
        expect(
          find.byKey(const ValueKey('story-read-more')),
          findsNothing,
          reason: 'a short story is not cut',
        );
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
        tester.widget<Text>(find.byKey(const ValueKey('story-text'))).data,
        'The Galata Bridge opened over the Golden Horn in 1875.',
      );
      expect(find.text('Story'), findsOneWidget);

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
        tester.widget<Text>(find.byKey(const ValueKey('story-text'))).data,
        'Yalnız Türkçe.',
      );
    });

    testWidgets('measured story height matches the widget', (tester) async {
      await loadGoldenFonts();
      final env = GuessTestEnv();
      _resumeWith(env, _result(story: _story()));
      await env.pump(tester, size: const Size(1440, 900));
      await _finish(tester);
      final card = find.byType(StoryCard);
      final size = tester.getSize(card);
      final widget = tester.widget<StoryCard>(card);
      final h = StoryCard.measureHeight(
        tester.element(card),
        labels: widget.labels,
        text: widget.text,
        hasSource: true,
        width: size.width,
        density: widget.density,
      );
      expect(h, closeTo(size.height, 2));
    });
  });

  group('no page scroll with hints + story', () {
    for (final size in const [
      Size(1920, 910),
      Size(1440, 900),
      Size(1440, 800),
      Size(1366, 650),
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
        // The card under the photo, or (when it cannot fit) the caption
        // button: never both, never neither.
        final card = find.byType(StoryCard);
        final button = find.byKey(const ValueKey('story-caption-button'));
        expect(
          card.evaluate().length + button.evaluate().length,
          1,
          reason: 'exactly one way to the story',
        );
        if (card.evaluate().isNotEmpty) {
          expect(tester.getRect(card).bottom, lessThanOrEqualTo(size.height));
        }
        final next = tester.getRect(buttonLabeled('Sonraki tur'));
        expect(next.bottom, lessThanOrEqualTo(size.height));
        final photo = tester.getSize(
          find.byKey(const ValueKey('photo-round-1')),
        );
        expect(photo.width / photo.height, closeTo(1.5, 0.02));
      });
    }
  });

  testWidgets('1366x650: the story opens from the caption button', (
    tester,
  ) async {
    await loadGoldenFonts();
    final share = FakeShareActions();
    final env = GuessTestEnv(share: share);
    _resumeWith(env, _result(story: _story()));
    await env.pump(tester, size: const Size(1366, 650));
    await _finish(tester);
    expect(find.byType(StoryCard), findsNothing);
    final button = find.byKey(const ValueKey('story-caption-button'));
    expect(button, findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('story-dialog')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('story-dialog-text'))).data,
      _longStory,
    );
    await tester.tap(find.byKey(const ValueKey('story-dialog-source')));
    await tester.pump();
    expect(share.opened, [Uri.parse('https://example.org/galata')]);
    await tester.tap(find.byKey(const ValueKey('story-dialog-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('story-dialog')), findsNothing);
  });

  testWidgets('tall window: the card, no caption button', (tester) async {
    await loadGoldenFonts();
    final env = GuessTestEnv();
    _resumeWith(env, _result(story: _story()));
    await env.pump(tester, size: const Size(1920, 1200));
    await _finish(tester);
    expect(find.byType(StoryCard), findsOneWidget);
    expect(find.byKey(const ValueKey('story-caption-button')), findsNothing);
  });

  group('story card or caption button: photo >= storyCardMinPhotoWidth', () {
    // (window, hints, expects the card?) measured with the real fonts
    const cases = [
      (Size(1920, 1080), 3, true),
      (Size(1920, 910), 3, false), // A12.1: taller Barlow lines
      (Size(1536, 864), 3, true),
      (Size(1440, 900), 3, true),
      (Size(1440, 800), 3, false), // A12.1: taller Barlow lines
      (Size(1366, 768), 3, false), // the card would leave a 472 px photo
      (Size(1280, 720), 3, false),
      (Size(1366, 650), 3, false),
      (Size(1366, 768), 0, true),
      (Size(1366, 650), 0, true),
    ];
    for (final (size, hints, card) in cases) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()} $hints hints '
          '-> ${card ? 'card' : 'caption button'}', (tester) async {
        await loadGoldenFonts();
        final env = GuessTestEnv();
        _resumeWith(
          env,
          makeResult(
            allHints: [for (var i = 1; i <= hints; i++) hintCard(i)],
            story: _story(),
          ),
        );
        await env.pump(tester, size: size);
        await _finish(tester);
        final cardFinder = find.byType(StoryCard);
        final button = find.byKey(const ValueKey('story-caption-button'));
        expect(cardFinder.evaluate().isNotEmpty, card);
        expect(button.evaluate().isNotEmpty, !card);
        final photo = tester.getSize(
          find.byKey(const ValueKey('photo-round-1')),
        );
        if (card) {
          expect(
            photo.width,
            greaterThanOrEqualTo(AppSizes.storyCardMinPhotoWidth - 0.5),
            reason: 'the card never squeezes the photo below the token',
          );
        }
        expect(_pageScroll(tester), 0);
      });
    }

    testWidgets('a window narrower than the token keeps the card when it '
        'does not shrink the photo', (tester) async {
      await loadGoldenFonts();
      final env = GuessTestEnv();
      _resumeWith(env, makeResult(story: _story()));
      await env.pump(tester, size: const Size(1000, 800));
      await _finish(tester);
      expect(find.byType(StoryCard), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('mobile result with the story', () {
    for (final size in const [
      Size(360, 740),
      Size(390, 844),
      Size(768, 1024),
      Size(932, 430),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: story card, '
          'no overflow, 44 px targets', (tester) async {
        await loadGoldenFonts();
        final handle = tester.ensureSemantics();
        final env = GuessTestEnv(share: FakeShareActions());
        _resumeWith(env, _result(story: _story()));
        await env.pump(tester, size: size);
        await _finish(tester);
        expect(tester.takeException(), isNull);
        expect(find.byType(StoryCard), findsOneWidget);
        final text = tester.widget<Text>(
          find.byKey(const ValueKey('story-text')),
        );
        expect(text.maxLines, 4);
        expect(smallTapTargets(tester), isEmpty);
        handle.dispose();
      });
    }

    testWidgets('the hints sheet lists every card of the closed round', (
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
