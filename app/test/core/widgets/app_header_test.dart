import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/app_header.dart';

import 'test_helpers.dart';

Widget _header({List<Widget>? trailing, double? spacing}) => AppHeader(
  leading: const SizedBox(key: ValueKey('leading'), width: 120, height: 40),
  trailing:
      trailing ??
      const [
        SizedBox(key: ValueKey('t1'), width: 100, height: 40),
        SizedBox(key: ValueKey('t2'), width: 100, height: 40),
      ],
  trailingSpacing: spacing ?? 8,
);

void main() {
  final root = find.byType(AppHeader);

  testWidgets('full width with 1px bottom border', (tester) async {
    await pumpApp(tester, _header());
    expect(tester.getSize(root).width, 1000);
    final d = boxDecoration(tester, root);
    final border = d.border! as Border;
    expect(border.bottom.color, AppColors.border);
    expect(border.bottom.width, 1);
    expect(border.top, BorderSide.none);
  });

  testWidgets('padding: vertical 20, horizontal 32 on desktop', (tester) async {
    await pumpApp(tester, _header());
    expect(
      firstContainer(tester, root).padding,
      const EdgeInsets.symmetric(vertical: 20, horizontal: 32),
    );
  });

  testWidgets('padding: horizontal 16 on compact width', (tester) async {
    await pumpApp(tester, _header(), size: const Size(500, 800));
    expect(
      firstContainer(tester, root).padding,
      const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
    );
  });

  testWidgets('content is at most 1440 wide', (tester) async {
    await pumpApp(tester, _header(), size: const Size(2200, 800));
    expect(tester.getSize(root).width, 2200);
    final leading = tester.getRect(find.byKey(const ValueKey('leading')));
    final last = tester.getRect(find.byKey(const ValueKey('t2')));
    expect(last.right - leading.left, lessThanOrEqualTo(1440));
    expect(last.right - leading.left, 1440);
  });

  testWidgets('leading on the left, trailing on the right', (tester) async {
    await pumpApp(tester, _header());
    expect(tester.getRect(find.byKey(const ValueKey('leading'))).left, 32);
    expect(tester.getRect(find.byKey(const ValueKey('t2'))).right, 1000 - 32);
  });

  testWidgets('trailing spacing defaults to 8 and is configurable', (
    tester,
  ) async {
    await pumpApp(tester, _header());
    expect(
      tester.getRect(find.byKey(const ValueKey('t2'))).left -
          tester.getRect(find.byKey(const ValueKey('t1'))).right,
      8,
    );
    await pumpApp(tester, _header(spacing: 20));
    expect(
      tester.getRect(find.byKey(const ValueKey('t2'))).left -
          tester.getRect(find.byKey(const ValueKey('t1'))).right,
      20,
    );
  });

  testWidgets('wraps to a new row (16px apart) when it does not fit', (
    tester,
  ) async {
    await pumpApp(
      tester,
      _header(
        trailing: const [
          SizedBox(key: ValueKey('wide'), width: 300, height: 40),
        ],
      ),
      size: const Size(400, 800),
    );
    final leading = tester.getRect(find.byKey(const ValueKey('leading')));
    final wide = tester.getRect(find.byKey(const ValueKey('wide')));
    expect(wide.top - leading.bottom, 16);
  });
}
