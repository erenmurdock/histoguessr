import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/answer_caption.dart';

Widget _host(double width) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(
    body: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        child: ResultHintsCard(
          title: 'İpuçları',
          hints: List.generate(
            3,
            (i) => ResultHint(title: 'Başlık ${i + 1}', body: 'Gövde ${i + 1}'),
          ),
        ),
      ),
    ),
  ),
);

/// The hints card of the (desktop) round result: three columns when wide, one
/// column when narrow (moved here from the old narrow-screen test, A9.1a: the
/// phone shows hints in a sheet instead).
void main() {
  testWidgets('narrow width: a single column', (tester) async {
    await tester.pumpWidget(_host(400));
    final a = tester.getTopLeft(find.text('Başlık 1'));
    final b = tester.getTopLeft(find.text('Başlık 2'));
    expect(b.dx, a.dx);
    expect(b.dy, greaterThan(a.dy));
  });

  testWidgets('wide width: three columns', (tester) async {
    await tester.pumpWidget(_host(900));
    final a = tester.getTopLeft(find.text('Başlık 1'));
    final b = tester.getTopLeft(find.text('Başlık 2'));
    final c = tester.getTopLeft(find.text('Başlık 3'));
    expect(b.dy, a.dy);
    expect(c.dy, a.dy);
    expect(c.dx, greaterThan(b.dx));
  });
}
