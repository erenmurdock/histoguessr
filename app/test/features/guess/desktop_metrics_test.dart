import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/guess_map.dart';
import 'package:histoguessr/core/map/map_fit.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/widgets/film_frame.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/photo_stage.dart';
import 'package:histoguessr/features/guess/desktop/desktop_metrics.dart';

const _sizes = [
  Size(1920, 910),
  Size(1536, 730),
  Size(1440, 900),
  Size(1366, 650),
  Size(1024, 768),
  Size(900, 500),
];

void main() {
  group('desktop metrics (A12.2 new layout)', () {
    test('side column: clamp(window x 0.27, 330, 430)', () {
      expect(DesktopGuessMetrics.of(const Size(900, 500)).sideWidth, 330);
      expect(
        DesktopGuessMetrics.of(const Size(1440, 900)).sideWidth,
        closeTo(388.8, 0.01),
      );
      expect(DesktopGuessMetrics.of(const Size(1920, 910)).sideWidth, 430);
    });

    test('film column fills the rest: margin 18, column gap 16', () {
      for (final s in _sizes) {
        final m = DesktopGuessMetrics.of(s);
        expect(
          m.filmWidth + AppSizes.desktopColumnGap + m.sideWidth + 18,
          closeTo(s.width, 0.001),
        );
        expect(m.photoFrame.left, 18);
        expect(m.photoFrame.right, closeTo(m.filmWidth, 0.001));
      }
    });

    test('film holes only from 600 px of window height', () {
      expect(DesktopGuessMetrics.of(const Size(1366, 650)).perforations, true);
      expect(DesktopGuessMetrics.of(const Size(900, 599)).perforations, false);
      final low = DesktopGuessMetrics.of(const Size(900, 500));
      expect(low.photoFrame.top, 18, reason: 'the holes give their room');
      expect(low.photoFrame.bottom, 500 - 18);
    });

    for (final phase in DesktopPhase.values) {
      test('${phase.name}: the map keeps >= 120 px at every size', () {
        for (final s in _sizes) {
          final m = DesktopGuessMetrics.of(s, phase: phase);
          expect(
            m.mapHeight,
            greaterThanOrEqualTo(120),
            reason: '$s -> ${m.tier.name}',
          );
        }
      });
    }

    test('tiers step down with the window height', () {
      expect(DesktopGuessMetrics.of(const Size(1440, 900)).tier.name, 'normal');
      final low = DesktopGuessMetrics.of(const Size(900, 500));
      expect(low.tier.titles, isFalse, reason: 'titles go at 900x500');
      final result = DesktopGuessMetrics.of(
        const Size(900, 500),
        phase: DesktopPhase.result,
      );
      expect(result.tier.timeline, isFalse, reason: 'timeline simplified');
      expect(
        DesktopGuessMetrics.of(
          const Size(1440, 900),
          phase: DesktopPhase.result,
        ).tier.timeline,
        isTrue,
      );
    });

    test('enlarged map: 65 % of the photo at its bottom-right corner', () {
      final m = DesktopGuessMetrics.of(const Size(1440, 900));
      final r = m.enlargedMapRect;
      final photo = m.photoRect;
      expect(r.width, closeTo(photo.width * 0.65, 0.01));
      expect(r.right, closeTo(photo.right - AppSizes.photoOverlayInset, 0.01));
      expect(
        r.bottom,
        closeTo(photo.bottom - AppSizes.photoOverlayInset, 0.01),
      );
      for (final s in _sizes) {
        final e = DesktopGuessMetrics.of(s).enlargedMapRect;
        final p = DesktopGuessMetrics.of(s).photoRect;
        expect(e.left, greaterThanOrEqualTo(p.left));
        expect(e.top, greaterThan(p.top + AppSizes.photoOverlayInset));
      }
    });
  });

  group('film holes', () {
    test('whole holes only: first at 0, last ends at the width', () {
      for (final w in [66.0, 300.0, 977.5, 1400.0]) {
        final xs = filmHolePositions(w);
        expect(xs.first, 0);
        expect(xs.last + AppSizes.filmHoleWidth, closeTo(w, 0.001));
        for (var i = 1; i < xs.length; i++) {
          // 34 px from one hole's start to the next (16 + 18), stretched by
          // less than one pitch over the whole row.
          final pitch = xs[i] - xs[i - 1];
          expect(pitch, greaterThanOrEqualTo(AppSizes.filmHolePitch - 0.001));
          expect(
            (pitch - AppSizes.filmHolePitch) * (xs.length - 1),
            lessThan(AppSizes.filmHolePitch),
          );
        }
      }
    });

    test('a phase slides the row (A12.3)', () {
      final xs = filmHolePositions(500, phase: 20);
      expect(xs.first, lessThan(20 + 0.001));
      expect(xs.any((x) => x == 0), isFalse);
    });
  });

  group('photo fit (threshold 45 %)', () {
    const box = Size(1000, 700);
    test('landscape photos cover unless less than 45 % would show', () {
      expect(initialPhotoFit(const Size(1500, 1000), box), BoxFit.cover);
      expect(initialPhotoFit(const Size(1250, 1000), box), BoxFit.cover);
      // 3:1 panorama shows ~48 %: still cover; 4:1 shows ~36 %: contain.
      expect(initialPhotoFit(const Size(3000, 1000), box), BoxFit.cover);
      expect(initialPhotoFit(const Size(4000, 1000), box), BoxFit.contain);
    });

    test('portrait photos are always contained', () {
      expect(initialPhotoFit(const Size(1000, 1050), box), BoxFit.contain);
      expect(initialPhotoFit(const Size(1000, 1500), box), BoxFit.contain);
    });

    test('cover pan never shows an edge; zoom-out stays centred', () {
      const viewport = Size(800, 500);
      final content = coverSize(const Size(1600, 800), viewport);
      expect(content, const Size(1000, 500));
      final far = Matrix4.identity()..translateByDouble(400, -300, 0, 1);
      final c = clampContentTransform(far, viewport, content).getTranslation();
      expect(c.x, 0, reason: 'left edge never comes in');
      expect(c.y, 0, reason: 'height equals the viewport: no vertical pan');
      final left = Matrix4.identity()..translateByDouble(-900, 0, 0, 1);
      expect(
        clampContentTransform(left, viewport, content).getTranslation().x,
        -200,
      );
    });
  });

  group('flap digits', () {
    test('the digit is ~69 % of the leaf, centred for every height', () {
      for (final h in [44.0, 60.0, 84.0, 120.0, 128.0]) {
        final fs = flapFontSize(h);
        final ink = fs * AppTextStyles.flapCapShare;
        expect(ink / h, closeTo(AppTextStyles.flapDigitShare, 0.001));
        // Ink centre in a line box of height 1.0, then the shift.
        final baseline = fs * AppTextStyles.flapBaselineShare;
        final inkCentre = baseline - ink / 2 + flapDigitShift(fs);
        expect(inkCentre, closeTo(fs / 2, 0.001));
      }
      expect(flapFontSize(128) * AppTextStyles.flapCapShare, closeTo(88, 0.1));
    });
  });

  group('result map camera room', () {
    test('room for the captions, the buttons and the attribution', () {
      final p = resultFitPadding(
        captions: const ['Tahminin · İzmir civarı', 'Gerçek · İstanbul'],
        controlsWidth: 52,
        attributionHeight: 34,
      );
      final widest = captionPillSize('Tahminin · İzmir civarı').width;
      expect(p.left, closeTo(widest / 2 + 12, 0.01));
      expect(p.right, greaterThanOrEqualTo(52 + 12));
      expect(p.top, greaterThan(resultPinHeight));
      expect(p.bottom, 34 + 12);
    });

    test('the map never gives more than 35 % per side', () {
      final c = GuessMapConfig.clampFitPadding(
        const EdgeInsets.all(400),
        const Size(300, 200),
      );
      expect(c.left, closeTo(105, 0.001));
      expect(c.top, closeTo(70, 0.001));
    });
  });
}
