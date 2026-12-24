import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/answer_caption.dart';
import 'package:histoguessr/core/widgets/info_pill.dart';
import 'package:histoguessr/core/widgets/round_result_cards.dart';
import 'package:histoguessr/core/year/timeline_layout.dart';

Widget _wrap(Widget child, {double width = 340}) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, child: child),
    ),
  ),
);

TimelineBar _bar(int? guess, int answer, {int? answerMax}) {
  final layout = TimelineLayout.compute(
    guessYear: guess,
    answerMin: answer,
    answerMax: answerMax ?? answer,
  );
  return TimelineBar(
    layout: layout,
    texts: TimelineTexts(
      guessCaption: 'Tahmin',
      actualCaption: 'Gerçek',
      guessYear: guess?.toString(),
      actualYear: '$answer',
      axisStart: '${layout.axisMin}',
      axisEnd: '${layout.axisMax}',
    ),
  );
}

void main() {
  group('TimelineBar', () {
    testWidgets('is 54 px high; markers are placed by the layout ratios', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_bar(1850, 1900)));
      expect(tester.getSize(find.byType(TimelineBar)).height, 54);

      final bar = tester.getRect(find.byType(TimelineBar));
      final guess = tester.getCenter(
        find.byKey(const ValueKey('timeline-guess')),
      );
      final actual = tester.getCenter(
        find.byKey(const ValueKey('timeline-actual')),
      );
      final layout = TimelineLayout.compute(
        guessYear: 1850,
        answerMin: 1900,
        answerMax: 1900,
      );
      expect(guess.dx - bar.left, closeTo(layout.guessRatio! * bar.width, 0.5));
      expect(
        actual.dx - bar.left,
        closeTo(layout.answerRatio * bar.width, 0.5),
      );
      expect(guess.dx, lessThan(actual.dx));
      expect(
        tester.getSize(find.byKey(const ValueKey('timeline-guess'))),
        const Size(12, 12),
      );
    });

    testWidgets('the band spans the answer range', (tester) async {
      await tester.pumpWidget(_wrap(_bar(1920, 1900, answerMax: 1910)));
      final layout = TimelineLayout.compute(
        guessYear: 1920,
        answerMin: 1900,
        answerMax: 1910,
      );
      final band = tester.getSize(find.byKey(const ValueKey('timeline-band')));
      final width = tester.getSize(find.byType(TimelineBar)).width;
      expect(
        band.width,
        closeTo((layout.bandEndRatio! - layout.bandStartRatio!) * width, 0.5),
      );
    });

    testWidgets('close markers: the two captions do not overlap', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_bar(1899, 1900)));
      final guessCaption = tester.getRect(find.text('Tahmin'));
      final actualCaption = tester.getRect(find.text('Gerçek'));
      expect(guessCaption.overlaps(actualCaption), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no guess: only the actual marker', (tester) async {
      await tester.pumpWidget(_wrap(_bar(null, 1900)));
      expect(find.byKey(const ValueKey('timeline-guess')), findsNothing);
      expect(find.text('Tahmin'), findsNothing);
      expect(find.text('Gerçek'), findsOneWidget);
    });

    testWidgets('narrow width: no overflow', (tester) async {
      await tester.pumpWidget(_wrap(_bar(1000, 1900), width: 200));
      expect(tester.takeException(), isNull);
    });
  });

  group('RoundScoreCard', () {
    testWidgets('counts up with the animation and shows the penalty', (
      tester,
    ) async {
      final progress = ValueNotifier<double>(0);
      addTearDown(progress.dispose);
      await tester.pumpWidget(
        _wrap(
          RoundScoreCard(
            title: 'Bu tur',
            score: 6969,
            outOf: '/ 10.000 puan',
            languageCode: 'tr',
            penaltyText: 'İpucu cezası −1.000',
            progress: _Notifier(progress),
          ),
        ),
      );
      Text score() =>
          tester.widget<Text>(find.byKey(const ValueKey('round-score')));
      expect(score().data, '0');
      progress.value = 0.5;
      await tester.pump();
      expect(score().data, '3.485'); // 3484.5 rounds away from zero
      progress.value = 1;
      await tester.pump();
      expect(score().data, '6.969');
      expect(find.text('İpucu cezası −1.000'), findsOneWidget);
    });
  });

  group('InfoPill delta', () {
    testWidgets('shows the gain in the success colour', (tester) async {
      await tester.pumpWidget(
        _wrap(const InfoPill(label: 'Puan', value: '13.600', delta: '+6.969')),
      );
      final gain = tester.widget<Text>(
        find.byKey(const ValueKey('score-gain')),
      );
      expect(gain.data, '+6.969');
      expect(gain.style!.color, AppColors.success);
    });

    testWidgets('no delta, no gain text', (tester) async {
      await tester.pumpWidget(
        _wrap(const InfoPill(label: 'Puan', value: '13.600')),
      );
      expect(find.byKey(const ValueKey('score-gain')), findsNothing);
    });
  });

  group('AnswerCaption', () {
    testWidgets('eyebrow, title · year and an optional source line', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const AnswerCaption(
            eyebrow: 'DOĞRU CEVAP',
            title: 'Galata Köprüsü',
            yearText: 'MS 1905',
            sourceLine: 'Kaynak: X',
          ),
          width: 600,
        ),
      );
      expect(find.text('DOĞRU CEVAP'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-headline'))).data,
        'Galata Köprüsü · MS 1905',
      );
      expect(find.text('Kaynak: X'), findsOneWidget);
    });

    testWidgets('no title: the year alone', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const AnswerCaption(eyebrow: 'E', title: '', yearText: 'MÖ 331'),
          width: 600,
        ),
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-headline'))).data,
        'MÖ 331',
      );
      expect(find.byKey(const ValueKey('answer-source')), findsNothing);
    });
  });
}

/// Adapts a [ValueNotifier] to the `Animation<double>` the cards take.
class _Notifier extends Animation<double> {
  _Notifier(this._n);

  final ValueNotifier<double> _n;

  @override
  double get value => _n.value;

  @override
  void addListener(VoidCallback listener) => _n.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _n.removeListener(listener);

  @override
  void addStatusListener(AnimationStatusListener listener) {}

  @override
  void removeStatusListener(AnimationStatusListener listener) {}

  @override
  AnimationStatus get status => AnimationStatus.forward;
}
