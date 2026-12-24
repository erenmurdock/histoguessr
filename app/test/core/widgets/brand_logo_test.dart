import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/widgets/brand_logo.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('renders PastPin in one colour, display face 700', (
    tester,
  ) async {
    await pumpApp(tester, const BrandLogo());
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, 'PastPin');
    final style = text.style!;
    expect(style.fontFamily, AppTextStyles.fontFamilyDisplay);
    expect(style.fontWeight, FontWeight.w700);
    expect(style.fontSize, 28);
    expect(style.color, AppColors.textPrimary);
    expect(find.bySemanticsLabel('PastPin'), findsOneWidget);
  });

  testWidgets('can be drawn on a navy ground', (tester) async {
    await pumpApp(tester, const BrandLogo(color: AppColors.onDock));
    expect(
      tester.widget<Text>(find.byType(Text)).style!.color,
      AppColors.onDock,
    );
  });

  testWidgets('size parameter changes font size', (tester) async {
    await pumpApp(tester, const BrandLogo(size: 40));
    expect(tester.widget<Text>(find.byType(Text)).style!.fontSize, 40);
  });

  testWidgets('without onTap it is not interactive', (tester) async {
    await pumpApp(tester, const BrandLogo());
    expect(find.byType(InteractiveSurface), findsNothing);
  });

  testWidgets('onTap is called and hit area is at least 44x44', (tester) async {
    var n = 0;
    await pumpApp(tester, BrandLogo(onTap: () => n++));
    expectMinTouchTarget(tester, find.byType(InteractiveSurface));
    await tester.tap(find.byType(BrandLogo));
    expect(n, 1);
  });

  testWidgets('semantics label is the brand name', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, BrandLogo(onTap: () {}));
    expect(
      tester.getSemantics(find.byType(InteractiveSurface)),
      isSemantics(label: 'PastPin', isButton: true),
    );
    handle.dispose();
  });
}
