import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/widgets/avatar_picker.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';

import '../../helpers/tap_target_audit.dart';

class _Host extends StatefulWidget {
  const _Host({required this.width, this.initial = 3, this.enabled = true});

  final double width;
  final int initial;
  final bool enabled;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late int selected = widget.initial;
  final List<int> changes = [];

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            const TextField(key: ValueKey('before')),
            SizedBox(
              width: widget.width,
              child: AvatarPicker(
                selected: selected,
                groupLabel: 'Avatar',
                itemLabel: (id) => 'Avatar $id / 12',
                onChanged: widget.enabled
                    ? (id) => setState(() {
                        selected = id;
                        changes.add(id);
                      })
                    : null,
              ),
            ),
            const TextField(key: ValueKey('after')),
          ],
        ),
      ),
    );
  }
}

Finder choice(int id) => find.byKey(ValueKey('avatar-choice-$id'));

void main() {
  setUp(InputModality.reset);

  Future<_HostState> pump(
    WidgetTester tester, {
    double width = 4 * 64 + 3 * 12,
    int initial = 3,
    bool enabled = true,
  }) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _Host(width: width, initial: initial, enabled: enabled),
    );
    await tester.pump();
    return tester.state<_HostState>(find.byType(_Host));
  }

  Finder surface(int id) => find.descendant(
    of: choice(id),
    matching: find.byType(InteractiveSurface),
  );

  testWidgets('12 choices; tapping selects and shows a check badge', (
    tester,
  ) async {
    final host = await pump(tester);
    for (var id = 1; id <= 12; id++) {
      expect(choice(id), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('avatar-check')), findsOneWidget);
    await tester.tap(choice(8));
    await tester.pump();
    expect(host.changes, [8]);
    expect(host.selected, 8);
    expect(
      find.descendant(
        of: choice(8),
        matching: find.byKey(const ValueKey('avatar-check')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('semantics: a radio group, one checked item, labelled', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(find.bySemanticsLabel('Avatar 3 / 12'), findsOneWidget);
    expect(
      tester.getSemantics(surface(3)),
      isSemantics(
        label: 'Avatar 3 / 12',
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(surface(4)),
      isSemantics(
        label: 'Avatar 4 / 12',
        hasCheckedState: true,
        isChecked: false,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('every choice is at least 44 x 44 (narrow size too)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester, width: 300);
    for (var id = 1; id <= 12; id++) {
      final size = tester.getSize(choice(id));
      expect(size.width, greaterThanOrEqualTo(AppSizes.minTouchTarget));
      expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
    }
    expect(smallTapTargets(tester), isEmpty);
    handle.dispose();
  });

  testWidgets('keyboard: one tab stop; arrows / Home / End move and select', (
    tester,
  ) async {
    final host = await pump(tester); // 4 per row
    await tester.tap(find.byKey(const ValueKey('before')));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    // The selected avatar (3) has the focus: the only tab stop.
    final focused = FocusManager.instance.primaryFocus;
    expect(focused?.debugLabel, 'avatar-3');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(host.selected, 4);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(host.selected, 8);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(host.selected, 7);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(host.selected, 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(host.selected, 12);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(host.selected, 12, reason: 'stays at the end');
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(host.selected, 1);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'avatar-1');

    // Tab leaves the group in one step.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel ?? '',
      isNot(startsWith('avatar')),
    );
  });

  testWidgets('keyboard focus ring only after keyboard input', (tester) async {
    await pump(tester);
    await tester.tap(choice(5));
    await tester.pump();
    expect(find.byKey(const ValueKey('focus-ring')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.byKey(const ValueKey('focus-ring')), findsOneWidget);
  });

  testWidgets('disabled: nothing changes', (tester) async {
    final host = await pump(tester, enabled: false);
    await tester.tap(choice(9), warnIfMissed: false);
    await tester.pump();
    expect(host.changes, isEmpty);
  });
}
