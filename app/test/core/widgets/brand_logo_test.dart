import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/brand_logo.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('renders Histo in textPrimary and Guessr in accent', (
    tester,
  ) async {
    await pumpApp(tester, const BrandLogo());
    final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(span.style!.fontFamily, 'Fraunces');
    expect(span.style!.fontWeight, FontWeight.w700);
    expect(span.style!.fontSize, 28);
    expect(span.style!.letterSpacing, -0.5);
    final parts = span.children!.cast<TextSpan>();
    expect(parts[0].text, 'Histo');
    expect(parts[0].style!.color, AppColors.textPrimary);
    expect(parts[1].text, 'Guessr');
    expect(parts[1].style!.color, AppColors.accent);
  });

  testWidgets('size parameter changes font size', (tester) async {
    await pumpApp(tester, const BrandLogo(size: 40));
    final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(span.style!.fontSize, 40);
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
      isSemantics(label: 'HistoGuessr', isButton: true),
    );
    handle.dispose();
  });
}
