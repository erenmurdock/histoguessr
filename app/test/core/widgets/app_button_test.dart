import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'test_helpers.dart';

Widget _button({
  AppButtonVariant variant = AppButtonVariant.primary,
  AppButtonSize size = AppButtonSize.medium,
  VoidCallback? onPressed,
  bool fullWidth = false,
  IconData? leading,
  IconData? trailing,
}) => AppButton(
  label: 'Go',
  variant: variant,
  size: size,
  onPressed: onPressed,
  fullWidth: fullWidth,
  leadingIcon: leading,
  trailingIcon: trailing,
);

void main() {
  final root = find.byType(AppButton);

  group('variants', () {
    final cases =
        <
          AppButtonVariant,
          ({
            Color? bg,
            Color fg,
            Color? border,
            Color? hoverBg,
            Color? hoverFg,
            Color? hoverBorder,
          })
        >{
          AppButtonVariant.primary: (
            bg: AppColors.accent,
            fg: AppColors.onAccent,
            border: null,
            hoverBg: AppColors.accentLight,
            hoverFg: AppColors.onAccent,
            hoverBorder: null,
          ),
          AppButtonVariant.secondary: (
            bg: null,
            fg: AppColors.textPrimary,
            border: AppColors.borderStrong,
            hoverBg: AppColors.surfaceRaised,
            hoverFg: AppColors.textPrimary,
            hoverBorder: AppColors.borderStrong,
          ),
          AppButtonVariant.ghost: (
            bg: null,
            fg: AppColors.textPrimary,
            border: AppColors.border,
            hoverBg: null,
            hoverFg: AppColors.textPrimary,
            hoverBorder: AppColors.borderStrong,
          ),
          AppButtonVariant.tonal: (
            bg: AppColors.surfaceRaised,
            fg: AppColors.textPrimary,
            border: AppColors.border,
            hoverBg: AppColors.surfaceRaised,
            hoverFg: AppColors.textPrimary,
            hoverBorder: AppColors.borderStrong,
          ),
          AppButtonVariant.text: (
            bg: null,
            fg: AppColors.accentText,
            border: null,
            hoverBg: null,
            hoverFg: AppColors.textPrimary,
            hoverBorder: null,
          ),
          AppButtonVariant.dangerText: (
            bg: null,
            fg: AppColors.danger,
            border: null,
            hoverBg: null,
            hoverFg: AppColors.danger,
            hoverBorder: null,
          ),
        };

    cases.forEach((variant, c) {
      testWidgets('${variant.name} colors, normal and hover', (tester) async {
        await pumpApp(tester, _button(variant: variant, onPressed: () {}));
        var d = boxDecoration(tester, root);
        expect(d.color, c.bg);
        expect(borderColorOf(d), c.border);
        expect(textStyleOf(tester, 'Go').color, c.fg);

        await hoverOver(tester, root);
        d = boxDecoration(tester, root);
        expect(d.color, c.hoverBg);
        expect(borderColorOf(d), c.hoverBorder);
        expect(textStyleOf(tester, 'Go').color, c.hoverFg);
      });
    });
  });

  group('sizes', () {
    final cases = <AppButtonSize, (double, double, FontWeight, double, double)>{
      AppButtonSize.small: (44, 8, FontWeight.w700, 17, 16),
      AppButtonSize.medium: (48, 8, FontWeight.w700, 19, 20),
      AppButtonSize.large: (52, 8, FontWeight.w700, 20, 24),
      AppButtonSize.xlarge: (56, 8, FontWeight.w700, 22, 26),
    };
    cases.forEach((size, c) {
      testWidgets('${size.name}: height, radius, font, padding', (
        tester,
      ) async {
        await pumpApp(tester, _button(size: size, onPressed: () {}));
        expect(tester.getSize(root).height, c.$1);
        final container = firstContainer(tester, root);
        final d = container.decoration! as BoxDecoration;
        expect(d.borderRadius, BorderRadius.circular(c.$2));
        final style = textStyleOf(tester, 'Go');
        expect(style.fontWeight, c.$3);
        expect(style.fontSize, c.$4);
        // A12.1: buttons use the display face (Barlow Condensed).
        expect(style.fontFamily, AppTextStyles.fontFamilyDisplay);
        expect(container.padding, EdgeInsets.symmetric(horizontal: c.$5));
        expectMinTouchTarget(tester, root);
      });
    });
  });

  testWidgets('icons are 18px, 8px away from the label', (tester) async {
    await pumpApp(
      tester,
      _button(
        onPressed: () {},
        leading: LucideIcons.play,
        trailing: LucideIcons.arrowRight,
      ),
    );
    final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
    expect(icons.map((i) => i.size), [18, 18]);
    final label = tester.getRect(find.text('Go'));
    expect(label.left - tester.getRect(find.byType(Icon).first).right, 8);
    expect(tester.getRect(find.byType(Icon).last).left - label.right, 8);
  });

  testWidgets('fullWidth fills the available width', (tester) async {
    await pumpApp(tester, _button(onPressed: () {}, fullWidth: true));
    expect(tester.getSize(root).width, 1000);
  });

  testWidgets('onPressed is called', (tester) async {
    var n = 0;
    await pumpApp(tester, _button(onPressed: () => n++));
    await tester.tap(root);
    expect(n, 1);
  });

  testWidgets('disabled: 40% opacity, no tap, no hover, semantics disabled', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, _button());
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.4);
    await hoverOver(tester, root);
    expect(boxDecoration(tester, root).color, AppColors.accent);
    expect(
      tester.getSemantics(root),
      isSemantics(
        label: 'Go',
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
      ),
    );
    handle.dispose();
  });

  testWidgets('keyboard focus shows the ring', (tester) async {
    await pumpApp(tester, _button(onPressed: () {}));
    await focusWithKeyboard(tester);
    expect(find.byKey(const ValueKey('focus-ring')), findsOneWidget);
  });
}
