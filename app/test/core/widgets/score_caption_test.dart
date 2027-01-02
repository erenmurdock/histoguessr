// R1: the word "Puan" of the desktop status card never goes away.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/guess_side_panel.dart';
import 'package:histoguessr/core/widgets/time_chip.dart';

import '../../helpers/golden_helpers.dart' show loadGoldenFonts;

void main() {
  setUpAll(loadGoldenFonts);

  // The side column is 330 to 430 px wide; the card is 48 to 64 px high.
  for (final height in const [48.0, 56.0, 64.0]) {
    for (final padding in const [10.0, 16.0]) {
      testWidgets('card $height px high, $padding px inside', (tester) async {
        for (var width = 330.0; width <= 430; width += 10) {
          for (final score in const ['0', '945', '9.850', '50.000']) {
            for (final time in const [null, '9', '1:58']) {
              await tester.pumpWidget(
                MaterialApp(
                  home: Center(
                    child: SizedBox(
                      width: width,
                      child: GuessStatusCard(
                        round: 3,
                        roundCount: 5,
                        scoreText: score,
                        finalScoreText: '50.000',
                        timeText: time,
                        height: height,
                        horizontalPadding: padding,
                        animateScore: false,
                        labels: const GuessStatusLabels(
                          rounds: 'Tur 3 / 5',
                          scoreCaption: 'Puan',
                          scoreSemantic: 'Puan',
                          timeSemantic: 'Süre',
                        ),
                      ),
                    ),
                  ),
                ),
              );
              final why = '$width px, $score, $time';
              expect(tester.takeException(), isNull, reason: why);
              final card = tester.getRect(
                find.byKey(const ValueKey('status-card')),
              );
              final caption = tester.getRect(find.text('Puan'));
              final board = tester.getRect(find.byType(FlapNumber));
              for (final r in [caption, board]) {
                expect(card.contains(r.topLeft), isTrue, reason: why);
                expect(
                  card.contains(r.bottomRight - const Offset(1, 1)),
                  isTrue,
                  reason: why,
                );
              }
              expect(caption.overlaps(board), isFalse, reason: why);
              if (time != null) {
                final chip = tester.getRect(find.byType(TimeChip));
                expect(caption.overlaps(chip), isFalse, reason: why);
                expect(board.overlaps(chip), isFalse, reason: why);
              }
            }
          }
        }
      });
    }
  }
}
