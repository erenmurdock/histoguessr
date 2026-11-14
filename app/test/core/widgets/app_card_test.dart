import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/app_card.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(AppCard);

  final cases =
      <AppCardVariant, (Color bg, Color border, double radius, double padding)>{
        AppCardVariant.standard: (AppColors.surface, AppColors.border, 14, 20),
        AppCardVariant.highlight: (
          AppColors.surfaceRaised,
          AppColors.borderStrong,
          14,
          20,
        ),
        AppCardVariant.inset: (AppColors.background, AppColors.border, 10, 12),
      };

  cases.forEach((variant, c) {
    testWidgets('${variant.name}: colors, radius, padding', (tester) async {
      await pumpApp(tester, AppCard(variant: variant, child: const Text('x')));
      final container = firstContainer(tester, root);
      final d = container.decoration! as BoxDecoration;
      expect(d.color, c.$1);
      expect(borderColorOf(d), c.$2);
      expect((d.border! as Border).top.width, 1);
      expect(d.borderRadius, BorderRadius.circular(c.$3));
      expect(container.padding, EdgeInsets.all(c.$4));
    });
  });

  testWidgets('radius and padding can be overridden', (tester) async {
    await pumpApp(
      tester,
      const AppCard(radius: 20, padding: EdgeInsets.all(4), child: Text('x')),
    );
    final container = firstContainer(tester, root);
    expect(
      (container.decoration! as BoxDecoration).borderRadius,
      BorderRadius.circular(20),
    );
    expect(container.padding, const EdgeInsets.all(4));
  });

  testWidgets('shows its child', (tester) async {
    await pumpApp(tester, const AppCard(child: Text('hello')));
    expect(find.text('hello'), findsOneWidget);
  });
}
