import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';
import 'package:histoguessr/core/widgets/segmented_control.dart';

import 'test_helpers.dart';

const _options = [
  SegmentedOption(value: 1, label: 'One'),
  SegmentedOption(value: 2, label: 'Two'),
  SegmentedOption(value: 3, label: 'Three'),
];

Widget _control({int value = 1, ValueChanged<int>? onChanged}) => SizedBox(
  width: 400,
  child: SegmentedControl<int>(
    options: _options,
    value: value,
    onChanged: onChanged,
    semanticLabel: 'Group',
  ),
);

void main() {
  testWidgets('equal widths, 8px gap, 44px height, radius 8', (tester) async {
    await pumpApp(tester, _control(onChanged: (_) {}));
    final segs = find.byType(InteractiveSurface);
    final rects = [for (var i = 0; i < 3; i++) tester.getRect(segs.at(i))];
    expect(rects.map((r) => r.width).toSet().length, 1);
    expect(rects[0].width, (400 - 16) / 3);
    expect(rects[1].left - rects[0].right, 8);
    expect(rects.every((r) => r.height == 44), isTrue);
    final d = boxDecoration(tester, segs.first);
    expect(d.borderRadius, BorderRadius.circular(8));
    expectMinTouchTarget(tester, segs.first);
  });

  testWidgets('selected / unselected colors like SelectChip', (tester) async {
    await pumpApp(tester, _control(value: 2, onChanged: (_) {}));
    final segs = find.byType(InteractiveSurface);
    final selected = boxDecoration(tester, segs.at(1));
    expect(selected.color, AppColors.accent);
    expect(borderColorOf(selected), AppColors.accentText);
    expect(textStyleOf(tester, 'Two').color, AppColors.onAccent);
    final other = boxDecoration(tester, segs.at(0));
    expect(other.color, isNull);
    expect(borderColorOf(other), AppColors.border);
    expect(textStyleOf(tester, 'One').color, AppColors.textPrimary);
    expect(textStyleOf(tester, 'One').fontWeight, FontWeight.w600);
  });

  testWidgets('onChanged receives the tapped value', (tester) async {
    int? picked;
    await pumpApp(tester, _control(onChanged: (v) => picked = v));
    await tester.tap(find.text('Three'));
    expect(picked, 3);
  });

  testWidgets('disabled control does not call onChanged', (tester) async {
    await pumpApp(tester, _control());
    await tester.tap(find.text('Three'), warnIfMissed: false);
    expect(
      tester
          .widgetList<Opacity>(find.byType(Opacity))
          .every((o) => o.opacity == 0.4),
      isTrue,
    );
  });

  testWidgets('radio semantics: checked state and exclusive group', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, _control(value: 2, onChanged: (_) {}));
    final segs = find.byType(InteractiveSurface);
    expect(
      tester.getSemantics(segs.at(1)),
      isSemantics(
        label: 'Two',
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    expect(
      tester.getSemantics(segs.at(0)),
      isSemantics(
        label: 'One',
        hasCheckedState: true,
        isChecked: false,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    handle.dispose();
  });
}
