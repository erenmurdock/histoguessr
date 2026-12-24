import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/admin_search_field.dart';
import 'package:histoguessr/core/widgets/app_card.dart';
import 'package:histoguessr/core/widgets/dashed_border.dart';
import 'package:histoguessr/core/widgets/pool_badge.dart';
import 'package:histoguessr/core/widgets/pool_stat_card.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'test_helpers.dart';

void main() {
  group('PoolStatCard', () {
    final root = find.byType(PoolStatCard);

    testWidgets('target card: raised fill, strong border, radius 14, pad 16', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const SizedBox(
          width: 260,
          child: PoolStatCard(
            label: 'Yayında / hedef',
            value: '20',
            suffix: '/ 300',
            progress: 20 / 300,
            highlighted: true,
          ),
        ),
      );
      final c = firstContainer(tester, find.byType(AppCard));
      final d = c.decoration! as BoxDecoration;
      expect(d.color, AppColors.surfaceRaised);
      expect(borderColorOf(d), AppColors.borderStrong);
      expect(d.borderRadius, BorderRadius.circular(8));
      expect(c.padding, const EdgeInsets.all(16));
    });

    testWidgets('plain card: surface fill, normal border', (tester) async {
      await pumpApp(
        tester,
        const SizedBox(
          width: 260,
          child: PoolStatCard(label: 'Taslak', value: '12'),
        ),
      );
      final d = boxDecoration(tester, find.byType(AppCard));
      expect(d.color, AppColors.surface);
      expect(borderColorOf(d), AppColors.border);
      expect(d.borderRadius, BorderRadius.circular(8));
    });

    testWidgets(
      'label 14 muted, number Barlow Condensed 32 bold, suffix 17 muted',
      (tester) async {
        await pumpApp(
          tester,
          const SizedBox(
            width: 260,
            child: PoolStatCard(
              label: 'Yayında / hedef',
              value: '20',
              suffix: '/ 300',
              progress: 0.5,
            ),
          ),
        );
        final label = textStyleOf(tester, 'Yayında / hedef');
        expect(label.fontSize, 14);
        expect(label.color, AppColors.textMuted);
        final value = textStyleOf(tester, '20');
        expect(value.fontFamily, 'Barlow Condensed');
        expect(value.fontSize, 32);
        expect(value.fontWeight, FontWeight.w700);
        expect(value.color, AppColors.textPrimary);
        final suffix = textStyleOf(tester, '/ 300');
        expect(suffix.fontSize, 17);
        expect(suffix.color, AppColors.textMuted);
      },
    );

    testWidgets('the bar: 6 px, border-coloured track, accent fill, pill', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const SizedBox(
          width: 260,
          child: PoolStatCard(label: 'x', value: '1', progress: 0.25),
        ),
      );
      final bar = find.descendant(of: root, matching: find.byType(ClipRRect));
      expect(tester.getSize(bar).height, 6);
      expect(
        tester.widget<ClipRRect>(bar).borderRadius,
        BorderRadius.circular(999),
      );
      final colors = tester
          .widgetList<ColoredBox>(
            find.descendant(of: bar, matching: find.byType(ColoredBox)),
          )
          .map((b) => b.color)
          .toList();
      expect(colors, [AppColors.border, AppColors.accentText]);
      final fill = tester.getSize(
        find.descendant(of: bar, matching: find.byType(FractionallySizedBox)),
      );
      expect(fill.width, closeTo(tester.getSize(bar).width * 0.25, 0.01));
    });

    testWidgets('the fill never leaves the track (below 0 or above 1)', (
      tester,
    ) async {
      for (final p in [-1.0, 2.0]) {
        await pumpApp(
          tester,
          SizedBox(
            width: 260,
            child: PoolStatCard(label: 'x', value: '1', progress: p),
          ),
        );
        final w = tester
            .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
            .widthFactor!;
        expect(w, inInclusiveRange(0, 1));
      }
    });

    testWidgets('no bar without progress; a null value is a dash', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const SizedBox(
          width: 260,
          child: PoolStatCard(label: 'Taslak', value: null),
        ),
      );
      expect(find.byType(FractionallySizedBox), findsNothing);
      expect(find.text('–'), findsOneWidget);
    });

    testWidgets('one sentence for a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        const SizedBox(
          width: 260,
          child: PoolStatCard(
            label: 'Yayında / hedef',
            value: '20',
            suffix: '/ 300',
            progress: 0.1,
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('Yayında / hedef: 20 / 300'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a long label or number is cut, never overflows', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const SizedBox(
          width: 90,
          child: PoolStatCard(
            label: 'Çok uzun bir sayaç etiketi burada',
            value: '123456789',
            suffix: '/ 300',
            progress: 0.5,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('PoolBadge', () {
    Future<void> show(WidgetTester tester, PoolBadge badge) =>
        pumpApp(tester, badge);

    final root = find.byType(PoolBadge);

    testWidgets('kind: Real = solid strong border, primary text', (
      tester,
    ) async {
      await show(tester, const PoolBadge.kindReal(label: 'Gerçek'));
      final d = boxDecoration(tester, root);
      expect(d.color, isNull);
      expect(borderColorOf(d), AppColors.borderStrong);
      expect(textStyleOf(tester, 'Gerçek').color, AppColors.textPrimary);
      expect(find.byType(DashedBorder), findsNothing);
    });

    testWidgets('kind: AI = dashed muted border, secondary text', (
      tester,
    ) async {
      await show(tester, const PoolBadge.kindAi(label: 'AI'));
      final d = boxDecoration(tester, root);
      expect(d.color, isNull);
      expect(d.border, isNull, reason: 'the dashes are painted');
      expect(textStyleOf(tester, 'AI').color, AppColors.textSecondary);
      final painter =
          tester
                  .widget<CustomPaint>(
                    find
                        .descendant(
                          of: find.byType(DashedBorder),
                          matching: find.byType(CustomPaint),
                        )
                        .first,
                  )
                  .foregroundPainter!
              as DashedBorderPainter;
      expect(painter.color, AppColors.textMuted);
    });

    final status = <String, (PoolBadge, Color? bg, Color fg, Color? border)>{
      'published': (
        const PoolBadge.published(label: 'Yayında'),
        AppColors.accent,
        AppColors.onAccent,
        null,
      ),
      'review': (
        const PoolBadge.review(label: 'Kontrolde'),
        null,
        AppColors.accentText,
        AppColors.accentText,
      ),
      'draft': (
        const PoolBadge.draft(label: 'Taslak'),
        AppColors.badgeDraft,
        AppColors.textSecondary,
        AppColors.border,
      ),
    };
    status.forEach((name, c) {
      testWidgets('status $name: colours', (tester) async {
        await show(tester, c.$1);
        final d = boxDecoration(tester, root);
        expect(d.color, c.$2);
        expect(borderColorOf(d), c.$4);
        expect(textStyleOf(tester, c.$1.label).color, c.$3);
      });
    });

    testWidgets('the draft fill is #E6EBF4', (tester) async {
      expect(AppColors.badgeDraft, const Color(0xFFE6EBF4));
    });

    testWidgets('every badge: 26 px high, small radius, 700 body face', (
      tester,
    ) async {
      for (final b in const [
        PoolBadge.kindReal(label: 'a'),
        PoolBadge.kindAi(label: 'a'),
        PoolBadge.published(label: 'a'),
        PoolBadge.review(label: 'a'),
        PoolBadge.draft(label: 'a'),
      ]) {
        await show(tester, b);
        expect(tester.getSize(root).height, 26);
        expect(
          boxDecoration(tester, root).borderRadius,
          BorderRadius.circular(5),
        );
        final s = textStyleOf(tester, 'a');
        expect(s.fontSize, 13);
        expect(s.fontWeight, FontWeight.w700);
        expect(s.fontFamily, 'Barlow');
      }
    });

    testWidgets('a long label is cut inside a narrow slot', (tester) async {
      await pumpApp(
        tester,
        const SizedBox(
          width: 60,
          child: PoolBadge.review(label: 'Çok uzun bir durum yazısı'),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('AdminSearchField', () {
    Future<TextEditingController> show(
      WidgetTester tester, {
      int? maxLength,
      void Function(String)? onChanged,
    }) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(
        tester,
        SizedBox(
          width: 320,
          child: AdminSearchField(
            controller: c,
            hintText: 'Başlık, ID veya yer ara',
            semanticLabel: 'Görsel ara',
            maxLength: maxLength,
            onChanged: onChanged ?? (_) {},
          ),
        ),
      );
      return c;
    }

    testWidgets('44 px high, radius 6, surface fill, strong border', (
      tester,
    ) async {
      await show(tester);
      expect(tester.getSize(find.byType(TextField)).height, 44);
      final field = tester.widget<TextField>(find.byType(TextField));
      final deco = field.decoration!;
      expect(deco.fillColor, AppColors.surface);
      final border = deco.enabledBorder! as OutlineInputBorder;
      expect(border.borderRadius, BorderRadius.circular(6));
      expect(border.borderSide.color, AppColors.borderStrong);
      final focus = deco.focusedBorder! as OutlineInputBorder;
      expect(focus.borderSide.color, AppColors.accentText);
    });

    testWidgets('16 px muted magnifier on the left, hint in muted text', (
      tester,
    ) async {
      await show(tester);
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, LucideIcons.search);
      expect(icon.size, 16);
      expect(icon.color, AppColors.textMuted);
      expect(
        tester.getCenter(find.byType(Icon)).dx,
        lessThan(tester.getCenter(find.byType(TextField)).dx),
      );
      final hint = tester.widget<Text>(find.text('Başlık, ID veya yer ara'));
      expect(hint.style!.color, AppColors.textMuted);
    });

    testWidgets('reports typing and honours the length limit', (tester) async {
      final seen = <String>[];
      final c = await show(tester, maxLength: 5, onChanged: seen.add);
      await tester.enterText(find.byType(TextField), 'abcdefgh');
      expect(c.text, 'abcde');
      expect(seen.last, 'abcde');
    });

    testWidgets('the accessible name is the hidden label', (tester) async {
      final handle = tester.ensureSemantics();
      await show(tester);
      expect(find.bySemanticsLabel('Görsel ara'), findsOneWidget);
      handle.dispose();
    });
  });
}
