import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/legal/legal_page.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/core/widgets/legal_links.dart';

import '../../helpers/tap_target_audit.dart';

const _labels = LegalLabels(
  terms: 'Terms',
  privacy: 'Privacy',
  kvkk: 'KVKK notice',
  newTab: 'opens in a new tab',
);

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Widget host(
  LegalLabels labels,
  List<LegalPage> opened, {
  double width = 360,
  WrapAlignment alignment = WrapAlignment.center,
}) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: width,
        child: LegalLinks(
          labels: labels,
          alignment: alignment,
          onOpen: opened.add,
        ),
      ),
    ),
  ),
);

void main() {
  setUp(InputModality.reset);

  test('the pages map to the static site paths', () {
    expect(LegalPage.terms.path, '/kosullar');
    expect(LegalPage.privacy.path, '/gizlilik');
    expect(LegalPage.kvkk.path, '/kvkk');
    final base = Uri.parse('https://site.test/giris?donus=/oyna#x');
    expect(LegalPage.kvkk.uri(base).toString(), 'https://site.test/kvkk');
    expect(
      LegalPage.terms.uri(Uri.parse('http://localhost:5000/oyun/abc')).path,
      '/kosullar',
    );
  });

  test('link colours reach contrast 4.5 on the page and card backgrounds', () {
    for (final fg in [
      AppColors.textSecondary,
      AppColors.accentText,
      AppColors.textPrimary,
      AppColors.textMuted,
    ]) {
      for (final bg in [AppColors.background, AppColors.surface]) {
        expect(
          contrast(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$fg on $bg',
        );
      }
    }
  });

  testWidgets('three links, each opens its page once', (tester) async {
    final opened = <LegalPage>[];
    await tester.pumpWidget(host(_labels, opened));
    const pages = [LegalPage.terms, LegalPage.privacy, LegalPage.kvkk];
    for (final page in pages) {
      await tester.tap(find.byKey(ValueKey('legal-link-${page.name}')));
    }
    expect(opened, pages);
  });

  testWidgets('every link is a 44 px target and says it opens a new tab', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(_labels, []));
    expect(smallTapTargets(tester), isEmpty);
    for (final text in ['Terms', 'Privacy', 'KVKK notice']) {
      expect(
        find.bySemanticsLabel('$text, opens in a new tab'),
        findsOneWidget,
      );
    }
    handle.dispose();
  });

  testWidgets(
    'keyboard: Tab walks the links, the focus ring shows, Enter opens',
    (tester) async {
      final opened = <LegalPage>[];
      await tester.pumpWidget(host(_labels, opened));
      expect(find.byKey(const ValueKey('focus-ring')), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.byKey(const ValueKey('focus-ring')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened, [LegalPage.terms, LegalPage.privacy]);
    },
  );

  testWidgets('with a lead-in the KVKK notice stands on its own line', (
    tester,
  ) async {
    const labels = LegalLabels(
      terms: 'Terms',
      privacy: 'Privacy',
      kvkk: 'KVKK notice',
      newTab: 'new tab',
      kvkkLead: 'About your data:',
    );
    await tester.pumpWidget(host(labels, []));
    final terms = tester.getTopLeft(
      find.byKey(const ValueKey('legal-link-terms')),
    );
    final kvkk = tester.getTopLeft(
      find.byKey(const ValueKey('legal-link-kvkk')),
    );
    expect(find.text('About your data:'), findsOneWidget);
    expect(kvkk.dy, greaterThan(terms.dy + 40));
  });

  for (final width in [200.0, 280.0, 360.0, 932.0]) {
    testWidgets('no overflow at $width px', (tester) async {
      await tester.pumpWidget(host(_labels, [], width: width));
      expect(tester.takeException(), isNull);
    });
  }
}
