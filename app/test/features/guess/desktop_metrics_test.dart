import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/corner_map_card.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/photo_stage.dart';
import 'package:histoguessr/features/guess/desktop/desktop_metrics.dart';

void main() {
  test('dock and flap tiers', () {
    final big = DesktopGuessMetrics.of(const Size(1440, 900));
    expect(big.dockHeight, 172);
    expect(big.yearFlaps, FlapSize.large);
    expect(big.hintIconOnly, isFalse);

    final short = DesktopGuessMetrics.of(const Size(1366, 650));
    expect(short.dockHeight, 132);
    expect(short.yearFlaps, FlapSize.compact);
    expect(short.hintIconOnly, isFalse);

    final narrow = DesktopGuessMetrics.of(const Size(1024, 768));
    expect(narrow.dockHeight, 172);
    expect(narrow.yearFlaps, FlapSize.compact);
    expect(narrow.hintIconOnly, isTrue);

    final small = DesktopGuessMetrics.of(const Size(900, 500));
    expect(small.dockHeight, 132);
    expect(small.stepMinWidth, 48);
  });

  test('photo fit: cover unless less than 60 % would show', () {
    const box = Size(1440, 728);
    expect(initialPhotoFit(const Size(1600, 1067), box), BoxFit.cover);
    expect(initialPhotoFit(const Size(1600, 900), box), BoxFit.cover);
    // A portrait photo in a wide box shows ~34 %: contain.
    expect(initialPhotoFit(const Size(1000, 1500), box), BoxFit.contain);
    expect(initialPhotoFit(null, box), BoxFit.cover);
    expect(coverVisibleShare(const Size(100, 100), const Size(200, 100)), 0.5);
  });

  test('corner map sizes fit under the top boxes', () {
    for (final window in const [
      Size(900, 500),
      Size(1024, 768),
      Size(1366, 650),
      Size(1440, 900),
      Size(1920, 910),
    ]) {
      final m = DesktopGuessMetrics.of(window);
      final area = m.photoArea;
      final limit = DesktopGuessMetrics.cornerMapLimit(area);
      for (final s in CornerMapState.values) {
        final size = cornerMapCardSize(s, area, limit);
        expect(
          size.height,
          lessThanOrEqualTo(limit.height + 0.01),
          reason: '$window $s',
        );
        expect(size.width, lessThanOrEqualTo(limit.width + 0.01));
      }
    }
    final area = DesktopGuessMetrics.of(const Size(1440, 900)).photoArea;
    final limit = DesktopGuessMetrics.cornerMapLimit(area);
    expect(cornerMapCardSize(CornerMapState.base, area, limit).width, 316);
    expect(cornerMapCardSize(CornerMapState.hover, area, limit).width, 520);
    final big = cornerMapCardSize(CornerMapState.enlarged, area, limit);
    expect(big.width, closeTo(1440 * 0.65, 0.01));
    expect(big.height, closeTo(728 * 0.65, 0.01));
  });
}
