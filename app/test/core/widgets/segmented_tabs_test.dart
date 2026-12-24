import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_radius.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';
import 'package:histoguessr/core/widgets/segmented_control.dart';
import 'package:histoguessr/core/widgets/segmented_tabs.dart';

import 'test_helpers.dart';

const _options = [
  SegmentedOption(value: 'a', label: 'Alpha'),
  SegmentedOption(value: 'b', label: 'Beta'),
];

Widget _tabs({String value = 'a', ValueChanged<String>? onChanged}) =>
    SegmentedTabs<String>(
      options: _options,
      value: value,
      onChanged: onChanged,
      semanticLabel: 'Tabs',
    );

void main() {
  final root = find.byType(SegmentedTabs<String>);

  testWidgets('container: padding 4, radius 8, surface, 1px border', (
    tester,
  ) async {
    await pumpApp(tester, _tabs(onChanged: (_) {}));
    final c = firstContainer(tester, root);
    expect(c.padding, const EdgeInsets.symmetric(horizontal: 4));
    final d = c.decoration! as BoxDecoration;
    expect(d.color, AppColors.surface);
    expect(d.borderRadius, BorderRadius.circular(8));
    expect(borderColorOf(d), AppColors.border);
    // 4 + 40 + 4 overall height.
    expect(tester.getSize(root).height, 50);
  });

  testWidgets('tab visual is 40px tall; hit area is at least 44px', (
    tester,
  ) async {
    await pumpApp(tester, _tabs(onChanged: (_) {}));
    final tab = find.byType(InteractiveSurface).first;
    expectMinTouchTarget(tester, tab);
    final visual = find
        .descendant(of: tab, matching: find.byType(Container))
        .first;
    expect(tester.getSize(visual).height, 40);
    final d = tester.widget<Container>(visual).decoration! as BoxDecoration;
    expect(d.borderRadius, BorderRadius.circular(AppRadius.button));
    expect(
      tester.widget<Container>(visual).padding,
      const EdgeInsets.symmetric(horizontal: 18),
    );
  });

  testWidgets('selected and unselected colors', (tester) async {
    await pumpApp(tester, _tabs(onChanged: (_) {}));
    final tabs = find.byType(InteractiveSurface);
    final selected = boxDecoration(tester, tabs.at(0));
    expect(selected.color, AppColors.surfaceRaised);
    expect(borderColorOf(selected), AppColors.borderStrong);
    expect(textStyleOf(tester, 'Alpha').color, AppColors.textPrimary);
    final other = boxDecoration(tester, tabs.at(1));
    expect(other.color, isNull);
    expect(other.border, isNull);
    expect(textStyleOf(tester, 'Beta').color, AppColors.textSecondary);
    expect(textStyleOf(tester, 'Beta').fontWeight, FontWeight.w600);
  });

  testWidgets('hover brightens unselected tab text', (tester) async {
    await pumpApp(tester, _tabs(onChanged: (_) {}));
    await hoverOver(tester, find.text('Beta'));
    expect(textStyleOf(tester, 'Beta').color, AppColors.textPrimary);
  });

  testWidgets('onChanged is called with the tapped value', (tester) async {
    String? picked;
    await pumpApp(tester, _tabs(onChanged: (v) => picked = v));
    await tester.tap(find.text('Beta'));
    expect(picked, 'b');
  });

  testWidgets('disabled does not call onChanged', (tester) async {
    await pumpApp(tester, _tabs());
    await tester.tap(find.text('Beta'), warnIfMissed: false);
    expect(tester.widget<Opacity>(find.byType(Opacity).first).opacity, 0.4);
  });

  testWidgets('selected tab exposes selected semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, _tabs(onChanged: (_) {}));
    final tabs = find.byType(InteractiveSurface);
    expect(
      tester.getSemantics(tabs.at(0)),
      isSemantics(label: 'Alpha', isButton: true, isSelected: true),
    );
    expect(
      tester.getSemantics(tabs.at(1)),
      isSemantics(label: 'Beta', isButton: true, isSelected: false),
    );
    handle.dispose();
  });

  testWidgets('focus ring is shown on keyboard focus', (tester) async {
    await pumpApp(tester, _tabs(onChanged: (_) {}));
    await focusWithKeyboard(tester);
    expect(find.byKey(const ValueKey('focus-ring')), findsOneWidget);
  });
}
