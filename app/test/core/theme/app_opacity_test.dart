import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_opacity.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';

void main() {
  test('AppOpacity values', () {
    expect(AppOpacity.disabled, 0.4);
    expect(AppOpacity.overlay, 0.85);
    expect(AppOpacity.captionFade, 0.94);
    expect(AppOpacity.halo, 0.25);
    expect(AppOpacity.subLabel, 0.8);
  });

  test('AppSizes stroke and icon values', () {
    expect(AppSizes.borderWidth, 1);
    expect(AppSizes.focusRingWidth, 2);
    expect(AppSizes.focusRingGap, 2);
    expect(AppSizes.icon14, 14);
    expect(AppSizes.icon16, 16);
    expect(AppSizes.icon18, 18);
  });
}
