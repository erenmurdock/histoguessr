import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/app_icon_button.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'test_helpers.dart';

Widget _btn({
  AppIconButtonVariant variant = AppIconButtonVariant.overlay,
  AppIconButtonSize size = AppIconButtonSize.medium44,
  VoidCallback? onPressed,
}) => AppIconButton(
  icon: LucideIcons.maximize,
  semanticLabel: 'Enlarge',
  variant: variant,
  size: size,
  onPressed: onPressed,
);

void main() {
  final root = find.byType(AppIconButton);

  testWidgets('overlay colors', (tester) async {
    await pumpApp(tester, _btn(onPressed: () {}));
    final d = boxDecoration(tester, root);
    expect(d.color, AppColors.background.withValues(alpha: 0.85));
    expect(borderColorOf(d), AppColors.borderStrong);
    expect(tester.widget<Icon>(find.byType(Icon)).color, AppColors.textPrimary);
  });

  testWidgets('outline colors and hover', (tester) async {
    await pumpApp(
      tester,
      _btn(variant: AppIconButtonVariant.outline, onPressed: () {}),
    );
    var d = boxDecoration(tester, root);
    expect(d.color, isNull);
    expect(borderColorOf(d), AppColors.border);
    await hoverOver(tester, root);
    d = boxDecoration(tester, root);
    expect(borderColorOf(d), AppColors.borderStrong);
  });

  testWidgets('44 size: 44x44, radius 10', (tester) async {
    await pumpApp(tester, _btn(onPressed: () {}));
    expect(tester.getSize(root), const Size(44, 44));
    expect(boxDecoration(tester, root).borderRadius, BorderRadius.circular(10));
    expect(tester.widget<Icon>(find.byType(Icon)).size, 18);
  });

  testWidgets('36 size: visual 36 (radius 8) but hit area stays 44x44', (
    tester,
  ) async {
    await pumpApp(
      tester,
      _btn(size: AppIconButtonSize.small36, onPressed: () {}),
    );
    expect(tester.getSize(root), const Size(44, 44));
    expect(tester.widget<Icon>(find.byType(Icon)).size, 16);
    expect(firstContainer(tester, root).constraints?.maxWidth, 36);
    expect(
      tester.getSize(
        find.descendant(of: root, matching: find.byType(Container)).first,
      ),
      const Size(36, 36),
    );
    expect(boxDecoration(tester, root).borderRadius, BorderRadius.circular(8));
    expectMinTouchTarget(tester, root);
  });

  testWidgets(
    'onPressed called; a tap on the 44 hit area outside the 36 visual works',
    (tester) async {
      var n = 0;
      await pumpApp(
        tester,
        _btn(size: AppIconButtonSize.small36, onPressed: () => n++),
      );
      final topLeft = tester.getTopLeft(root);
      await tester.tapAt(topLeft + const Offset(1, 1));
      expect(n, 1);
    },
  );

  testWidgets('disabled does not call onPressed', (tester) async {
    await pumpApp(tester, _btn());
    await tester.tap(root, warnIfMissed: false);
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.4);
  });

  testWidgets('has semantics label and tooltip', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, _btn(onPressed: () {}));
    expect(tester.widget<Tooltip>(find.byType(Tooltip)).message, 'Enlarge');
    expect(
      tester.getSemantics(
        find.descendant(of: root, matching: find.byType(InteractiveSurface)),
      ),
      isSemantics(label: 'Enlarge', isButton: true),
    );
    handle.dispose();
  });
}
