@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/coordinate_format.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/map_overlay.dart';
import 'package:histoguessr/core/map/nearest_place.dart';
import 'package:histoguessr/core/widgets/where_card.dart';

import '../helpers/fake_guess_map.dart';
import '../helpers/golden_helpers.dart';

final _labels = WhereLabels(
  title: 'Nerede?',
  maxPoints: '5.000 puan',
  hint: 'Haritaya tıkla, iğneni bırak. Yakınlaştırıp ince ayar yapabilirsin.',
  mapSemanticLabel: 'Tahmin haritası',
  mapSemanticHint: 'İğneyi harita merkezine bırak',
  zoomIn: 'Yakınlaştır',
  zoomOut: 'Uzaklaştır',
  noPin: 'Henüz iğne bırakılmadı',
  nearPlace: (n) => '$n civarı',
  nearestPlace: (n) => 'En yakın: $n',
  mapLoading: 'Loading the map',
  mapFailed: 'The map could not be loaded',
  mapRetry: 'Try again',
  coordinates: const CoordinateLabels(
    north: 'K',
    south: 'G',
    east: 'D',
    west: 'B',
  ),
);

Widget _card(FakeMapProbe probe, {GeoPoint? selected, WhereResult? result}) =>
    Padding(
      padding: const EdgeInsets.all(24),
      child: SizedBox(
        width: 580,
        child: WhereCard(
          selected: selected,
          result: result,
          labels: _labels,
          languageCode: 'tr',
          mapBuilder: probe.build,
          onChanged: (_) {},
        ),
      ),
    );

// Real maps never enter goldens: the map is a fake (flat box + markers).
// Generate with
// `flutter test --update-goldens test/goldens/where_card_golden_test.dart`.
void main() {
  group('where card goldens (fake map)', () {
    const size = Size(630, 500);

    testWidgets('where_card_empty', (tester) async {
      await expectGolden(
        tester,
        _card(FakeMapProbe()),
        name: 'where_card_empty',
        size: size,
      );
    }, tags: ['golden']);

    testWidgets('where_card_pin', (tester) async {
      final probe = FakeMapProbe(
        candidates: [
          const PlaceCandidate(
            point: GeoPoint(41.05, 29.0),
            placeClass: PlaceClass.neighbourhood,
            name: 'Beşiktaş',
          ),
        ],
      );
      await expectGolden(
        tester,
        _card(probe, selected: const GeoPoint(41.0451, 29.0149)),
        name: 'where_card_pin',
        size: size,
      );
    }, tags: ['golden']);

    testWidgets('where_card_result', (tester) async {
      await expectGolden(
        tester,
        _card(
          FakeMapProbe(),
          selected: const GeoPoint(41.0451, 29.0149),
          result: const WhereResult(
            correct: GeoPoint(39.9334, 32.8597),
            acceptanceRadiusKm: 100,
          ),
        ),
        name: 'where_card_result',
        size: size,
      );
    }, tags: ['golden']);
  });
}
