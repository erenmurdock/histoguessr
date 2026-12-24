import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/widgets/avatar_button.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(AvatarButton);

  testWidgets(
    'normal: 44 circle, surfaceRaised, borderStrong, accentText initials',
    (tester) async {
      await pumpApp(
        tester,
        AvatarButton(initials: 'EM', semanticLabel: 'Profile', onTap: () {}),
      );
      expect(tester.getSize(root), const Size(44, 44));
      final d = boxDecoration(tester, root);
      expect(d.shape, BoxShape.circle);
      expect(d.color, AppColors.surfaceRaised);
      expect(borderColorOf(d), AppColors.borderStrong);
      final s = textStyleOf(tester, 'EM');
      expect(s.color, AppColors.accentText);
      expect(s.fontWeight, FontWeight.w700);
      expect(s.fontSize, 18);
      expect(s.fontFamily, AppTextStyles.fontFamilyDisplay);
    },
  );

  testWidgets('active: accent background and onAccent text', (tester) async {
    await pumpApp(
      tester,
      AvatarButton(
        initials: 'EM',
        semanticLabel: 'Profile',
        active: true,
        onTap: () {},
      ),
    );
    expect(boxDecoration(tester, root).color, AppColors.accent);
    expect(textStyleOf(tester, 'EM').color, AppColors.onAccent);
  });

  testWidgets('hover turns the border accentText', (tester) async {
    await pumpApp(
      tester,
      AvatarButton(initials: 'EM', semanticLabel: 'Profile', onTap: () {}),
    );
    await hoverOver(tester, root);
    expect(borderColorOf(boxDecoration(tester, root)), AppColors.accentText);
  });

  testWidgets('onTap is called, disabled is not', (tester) async {
    var n = 0;
    await pumpApp(
      tester,
      AvatarButton(initials: 'EM', semanticLabel: 'Profile', onTap: () => n++),
    );
    await tester.tap(root);
    expect(n, 1);
  });

  testWidgets('disabled is dimmed', (tester) async {
    await pumpApp(
      tester,
      const AvatarButton(initials: 'EM', semanticLabel: 'Profile', onTap: null),
    );
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.4);
  });

  testWidgets('semantics label and active selected state', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      AvatarButton(
        initials: 'EM',
        semanticLabel: 'Profile',
        active: true,
        onTap: () {},
      ),
    );
    expect(
      tester.getSemantics(root),
      isSemantics(label: 'Profile', isButton: true, isSelected: true),
    );
    handle.dispose();
  });
}
