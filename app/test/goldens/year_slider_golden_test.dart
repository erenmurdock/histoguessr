@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/year_slider_card.dart';

import '../helpers/golden_helpers.dart';

const _labels = YearSliderLabels(
  title: 'Ne zaman?',
  maxPoints: '5.000 puan',
  sliderHint: 'Yıl kaydırıcısı (yakın dönemler daha geniş)',
  semanticLabel: 'Tahmin edilen yıl',
  bc: 'MÖ',
  ad: 'MS',
  back10: '10 yıl geri',
  back1: '1 yıl geri',
  forward1: '1 yıl ileri',
  forward10: '10 yıl ileri',
);

Widget _card(int year) => Padding(
  padding: const EdgeInsets.all(24),
  child: SizedBox(
    width: 520,
    child: YearSliderCard(
      year: year,
      maxYear: 2026,
      labels: _labels,
      onChanged: (_) {},
    ),
  ),
);

// Kept separate from components_golden_test.dart on purpose: generate with
// `flutter test --update-goldens test/goldens/year_slider_golden_test.dart`.
void main() {
  group('year slider goldens', () {
    const size = Size(570, 350);

    testWidgets('year_slider_ad', (tester) async {
      await expectGolden(
        tester,
        _card(1909),
        name: 'year_slider_ad',
        size: size,
      );
    }, tags: ['golden']);

    testWidgets('year_slider_bc', (tester) async {
      await expectGolden(
        tester,
        _card(-499),
        name: 'year_slider_bc',
        size: size,
      );
    }, tags: ['golden']);
  });
}
