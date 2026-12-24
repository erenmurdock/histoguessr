import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

bool _fontsLoaded = false;

/// Path of the Lucide font inside the lucide_icons_flutter package
/// (declared in that package's pubspec.yaml: `assets/lucide.ttf`).
const String _lucideAssetInPackage = 'assets/lucide.ttf';

Future<void> _loadFamily(String family, List<String> assets) async {
  final loader = FontLoader(family);
  for (final asset in assets) {
    loader.addFont(rootBundle.load(asset));
  }
  await loader.load();
}

/// Loads Barlow, Barlow Condensed, the Cyrillic + Greek fallback and the
/// Lucide icon font so goldens render real
/// glyphs instead of the test font's blocks. Safe to call many times.
Future<void> loadGoldenFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (_fontsLoaded) return;

  await _loadFamily('Barlow Condensed', [
    'assets/fonts/barlow/BarlowCondensed-SemiBold.ttf',
    'assets/fonts/barlow/BarlowCondensed-Bold.ttf',
  ]);
  await _loadFamily('Barlow', [
    'assets/fonts/barlow/Barlow-Medium.ttf',
    'assets/fonts/barlow/Barlow-SemiBold.ttf',
    'assets/fonts/barlow/Barlow-Bold.ttf',
  ]);
  await _loadFamily('InterFallback', [
    'assets/fonts/inter/Inter-500-cyrillic-greek.ttf',
  ]);

  // Family name and package come from the icon data itself, not guessed.
  final icon = LucideIcons.camera;
  final package = icon.fontPackage!;
  await _loadFamily('packages/$package/${icon.fontFamily}', [
    'packages/$package/$_lucideAssetInPackage',
  ]);

  _fontsLoaded = true;
}

/// Switches focus highlighting to "keyboard" mode (so hover and focus rings
/// show) and restores the previous strategy when the test ends.
void useTraditionalFocusHighlight() {
  final previous = FocusManager.instance.highlightStrategy;
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() => FocusManager.instance.highlightStrategy = previous);
}

/// Pumps [child] inside AppTheme.light on the background color, at a fixed
/// [size] with devicePixelRatio 1, and waits for animations to finish.
Future<void> pumpGolden(
  WidgetTester tester,
  Widget child, {
  required Size size,
}) async {
  await loadGoldenFonts();
  useTraditionalFocusHighlight();
  InputModality.reset();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: ColoredBox(
        color: AppColors.background,
        child: Align(
          alignment: Alignment.topLeft,
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Moves a mouse pointer over [finder] (for hover goldens).
Future<void> hoverGolden(WidgetTester tester, Finder finder) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: Offset.zero);
  addTearDown(gesture.removePointer);
  await tester.pump();
  await gesture.moveTo(tester.getCenter(finder));
  await tester.pumpAndSettle();
}

/// Moves keyboard focus to the next focusable widget (for focus-ring goldens).
Future<void> focusNextGolden(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pumpAndSettle();
}

/// Pumps [child], optionally runs [act] (hover / keyboard focus), then
/// compares the whole surface with `<name>.png` next to the test file.
Future<void> expectGolden(
  WidgetTester tester,
  Widget child, {
  required String name,
  required Size size,
  Future<void> Function(WidgetTester tester)? act,
}) async {
  await pumpGolden(tester, child, size: size);
  if (act != null) await act(tester);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
}

/// Decodes every on-screen [Image] (e.g. the A11.0a avatar assets) for real,
/// outside the fake clock, then repaints: otherwise asset images stay blank
/// in a golden.
Future<void> precacheImages(WidgetTester tester) async {
  final elements = find.byType(Image).evaluate().toList();
  await tester.runAsync(() async {
    for (final e in elements) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump();
}
