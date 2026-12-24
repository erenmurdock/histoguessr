import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/theme/card_density.dart';
import 'package:histoguessr/core/widgets/story_card.dart';

import '../../helpers/golden_helpers.dart' show loadGoldenFonts;

const _labels = StoryLabels(
  title: 'Hikâye',
  readMore: 'Devamını oku',
  close: 'Kapat',
  source: 'Kaynak',
  newTab: 'yeni sekmede açılır',
);

final _long = List.filled(
  12,
  'Uzun bir hikâye cümlesi burada duruyor.',
).join(' ');

Widget _app(Widget child, {double width = 480}) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, child: child),
    ),
  ),
);

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('plain text: markup and links are shown as typed', (
    tester,
  ) async {
    const raw = '<script>x</script> **kalın** [bağ](https://a.b) <b>b</b>';
    await tester.pumpWidget(_app(const StoryCard(labels: _labels, text: raw)));
    expect(find.text(raw), findsOneWidget);
    expect(find.byType(RichText), findsWidgets);
    expect(find.byKey(const ValueKey('story-read-more')), findsNothing);
    expect(find.byKey(const ValueKey('story-source')), findsNothing);
  });

  testWidgets('a cut preview offers "Devamını oku"; preview lines by density', (
    tester,
  ) async {
    await tester.pumpWidget(_app(StoryCard(labels: _labels, text: _long)));
    expect(find.byKey(const ValueKey('story-read-more')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('story-text'))).maxLines,
      3,
    );
    await tester.pumpWidget(
      _app(StoryCard(labels: _labels, text: _long, density: CardDensity.tight)),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('story-text'))).maxLines,
      2,
    );
  });

  testWidgets('fullText: the whole story, no "Devamını oku"', (tester) async {
    await tester.pumpWidget(
      _app(StoryCard(labels: _labels, text: _long, fullText: true)),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('story-text'))).maxLines,
      isNull,
    );
    expect(find.byKey(const ValueKey('story-read-more')), findsNothing);
  });

  testWidgets('source link: says it opens a new tab, 44 px, calls back', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var opened = 0;
    await tester.pumpWidget(
      _app(
        StoryCard(labels: _labels, text: 'Kısa.', onOpenSource: () => opened++),
      ),
    );
    final link = find.byKey(const ValueKey('story-source'));
    expect(tester.getSize(link).height, greaterThanOrEqualTo(44));
    expect(
      find.bySemanticsLabel('Kaynak, yeni sekmede açılır'),
      findsOneWidget,
    );
    await tester.tap(link);
    expect(opened, 1);
    handle.dispose();
  });

  testWidgets('measureHeight equals the laid out card', (tester) async {
    for (final d in CardDensity.values) {
      for (final width in [320.0, 480.0, 900.0]) {
        for (final source in [false, true]) {
          await tester.pumpWidget(
            _app(
              StoryCard(
                labels: _labels,
                text: _long,
                density: d,
                onOpenSource: source ? () {} : null,
              ),
              width: width,
            ),
          );
          final card = find.byType(StoryCard);
          final h = StoryCard.measureHeight(
            tester.element(card),
            labels: _labels,
            text: _long,
            hasSource: source,
            width: width,
            density: d,
          );
          expect(
            h,
            closeTo(tester.getSize(card).height, 1.5),
            reason: '${d.name} $width source=$source',
          );
        }
      }
    }
  });
}
