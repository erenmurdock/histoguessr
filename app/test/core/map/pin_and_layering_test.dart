import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/map_layering.dart';
import 'package:histoguessr/core/map/pin_image.dart';
import 'package:histoguessr/core/theme/app_colors.dart';

void main() {
  group('pin colours (A5.4)', () {
    test(
      'the guess pin in the result is light (text colour), dark outline',
      () {
        final s = pinStyleFor(PinKind.guessResult);
        expect(s.fill, AppColors.textPrimary);
        expect(s.outline, AppColors.onAccent);
        expect(s.ring, isFalse);
      },
    );

    test('the actual pin is accent, with a ring', () {
      final s = pinStyleFor(PinKind.correct);
      expect(s.fill, AppColors.accent);
      expect(s.outline, AppColors.onAccent);
      expect(s.ring, isTrue);
    });

    test('the playing pin (A5.2b) is unchanged: accent with a dark dot', () {
      final s = pinStyleFor(PinKind.guess);
      expect(s.fill, AppColors.accent);
      expect(s.mark, AppColors.onAccent);
      expect(s.ring, isFalse);
    });

    test('no pin uses green', () {
      for (final k in PinKind.values) {
        final s = pinStyleFor(k);
        for (final c in [s.fill, s.outline, s.mark]) {
          expect(c, isNot(AppColors.success));
        }
      }
    });

    test('guess and actual pins differ in colour and shape', () {
      final g = pinStyleFor(PinKind.guessResult);
      final c = pinStyleFor(PinKind.correct);
      expect(g.fill, isNot(c.fill));
      expect(g.ring, isNot(c.ring));
    });
  });

  group('result line colours (tokens)', () {
    test('dark core, light halo', () {
      expect(AppColors.resultLine, AppColors.background);
      expect(AppColors.resultLineHalo.toARGB32(), 0xFFFFFFFF);
    });
  });

  group('layer order', () {
    test('captions are above the pins, the distance pill above everything', () {
      expect(MapLayering.captionZ, greaterThan(MapLayering.pinZ));
      expect(MapLayering.distancePillZ, greaterThan(MapLayering.captionZ));
    });

    test('the line layers sit below the symbols', () {
      expect(MapLayering.lineBelowSymbols, isTrue);
    });
  });
}
