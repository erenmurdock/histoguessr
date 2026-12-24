import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/widgets/nav_link.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(NavLink);

  testWidgets('normal: textPrimary, 500, body face, hover accentText', (
    tester,
  ) async {
    await pumpApp(tester, NavLink(label: 'Play', onTap: () {}));
    var s = textStyleOf(tester, 'Play');
    expect(s.color, AppColors.textPrimary);
    expect(s.fontWeight, FontWeight.w500);
    expect(s.fontSize, 16);
    expect(s.fontFamily, AppTextStyles.fontFamilyBody);
    await hoverOver(tester, root);
    s = textStyleOf(tester, 'Play');
    expect(s.color, AppColors.accentText);
  });

  testWidgets('active: accentText, 700 and a 3 px accent underline', (
    tester,
  ) async {
    await pumpApp(tester, NavLink(label: 'Play', active: true, onTap: () {}));
    final s = textStyleOf(tester, 'Play');
    expect(s.color, AppColors.accentText);
    expect(s.fontWeight, FontWeight.w700);
    final line = find.byKey(const ValueKey('nav-active-underline'));
    expect(line, findsOneWidget);
    expect(tester.getSize(line).height, 3);
    expect(
      tester
          .widget<ColoredBox>(
            find.descendant(of: line, matching: find.byType(ColoredBox)),
          )
          .color,
      AppColors.accent,
    );
    // The line stays inside the link's own box (no extra space).
    final box = tester.getRect(root);
    final rect = tester.getRect(line);
    expect(rect.bottom, lessThanOrEqualTo(box.bottom));
    expect(rect.top, greaterThan(tester.getRect(find.text('Play')).bottom));
  });

  testWidgets('the label is never clipped (themed default style)', (
    tester,
  ) async {
    for (final active in [false, true]) {
      await pumpApp(
        tester,
        DefaultTextStyle(
          style: const TextStyle(letterSpacing: 2),
          child: NavLink(label: 'Sıralama', active: active, onTap: () {}),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: root, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
      );
    }
  });

  testWidgets('inactive: no underline', (tester) async {
    await pumpApp(tester, NavLink(label: 'Play', onTap: () {}));
    expect(find.byKey(const ValueKey('nav-active-underline')), findsNothing);
  });

  testWidgets('active and inactive take the same size', (tester) async {
    await pumpApp(
      tester,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          NavLink(key: const ValueKey('a'), label: 'Günlük', onTap: () {}),
          NavLink(
            key: const ValueKey('b'),
            label: 'Günlük',
            active: true,
            onTap: () {},
          ),
        ],
      ),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('a'))),
      tester.getSize(find.byKey(const ValueKey('b'))),
    );
  });

  testWidgets('padding 12 / 14 and min 44px', (tester) async {
    await pumpApp(tester, NavLink(label: 'Play', onTap: () {}));
    final padding = tester.widget<Padding>(
      find.descendant(of: root, matching: find.byType(Padding)).first,
    );
    expect(
      padding.padding,
      const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
    );
    expectMinTouchTarget(tester, root);
  });

  testWidgets('onTap is called; null is disabled', (tester) async {
    var n = 0;
    await pumpApp(tester, NavLink(label: 'Play', onTap: () => n++));
    await tester.tap(root);
    expect(n, 1);
  });

  testWidgets('disabled does not react', (tester) async {
    await pumpApp(tester, const NavLink(label: 'Play', onTap: null));
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.4);
    await hoverOver(tester, root);
    expect(textStyleOf(tester, 'Play').color, AppColors.textPrimary);
  });

  testWidgets('semantics: link, selected when active', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, NavLink(label: 'Play', active: true, onTap: () {}));
    expect(
      tester.getSemantics(root),
      isSemantics(label: 'Play', isLink: true, isSelected: true),
    );
    handle.dispose();
  });
}
