import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/info_pill.dart';
import 'package:histoguessr/core/widgets/timeline_bar.dart';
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
}
