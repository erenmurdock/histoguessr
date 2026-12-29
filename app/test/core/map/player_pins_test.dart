import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/caption_layout.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/map_overlay.dart';
import 'package:histoguessr/core/map/player_pins.dart';
import 'package:histoguessr/core/map/result_camera.dart';

const _berlin = GeoPoint(52.5, 13.4);

/// The result maps of A13.6 with what lies over their corners.
const _maps = {
  'desktop': (
    Size(1050, 620),
    PlayerPinStyle.desktop,
    MapReservedAreas(
      topLeft: Size(230, 80),
      topRight: Size(360, 80),
      bottomLeft: Size(458, 190),
      bottomRight: Size(76, 140),
    ),
  ),
  'low desktop': (
    Size(860, 540),
    PlayerPinStyle.desktop,
    MapReservedAreas(
      topLeft: Size(230, 80),
      topRight: Size(360, 80),
      bottomLeft: Size(458, 190),
      bottomRight: Size(76, 140),
    ),
  ),
  'phone': (
    Size(390, 312),
    PlayerPinStyle.phone,
    MapReservedAreas(topRight: Size(60, 60), bottomLeft: Size(260, 56)),
  ),
};

List<GeoPoint> _around(GeoPoint at, int n, double degrees) => [
  for (var i = 0; i < n; i++)
    GeoPoint(
      at.lat + degrees * math.cos(i * 2.4) * (i / n),
      at.lng + degrees * math.sin(i * 2.4) * (i / n),
    ),
];

/// Mine is always the last one.
final Map<String, (GeoPoint?, List<GeoPoint>)> _rounds = {
  'one guess': (_berlin, [const GeoPoint(48.2, 16.4)]),
  'exactly right': (_berlin, [_berlin]),
  'everybody on the same spot': (
    _berlin,
    List.filled(10, const GeoPoint(48.2, 16.4)),
  ),
  'everybody exactly right': (_berlin, List.filled(10, _berlin)),
  'ten around the right place': (_berlin, _around(_berlin, 10, 3)),
  'ten across Europe': (_berlin, _around(_berlin, 10, 25)),
  'two ends of the world': (
    _berlin,
    const [
      GeoPoint(-33.9, 151.2),
      GeoPoint(37.8, -122.4),
      GeoPoint(-34.6, -58.4),
      GeoPoint(-33.9, 18.4),
      GeoPoint(35.7, 139.7),
    ],
  ),
  'north and south': (
    const GeoPoint(69.6, 18.9),
    const [GeoPoint(-54.8, -68.3), GeoPoint(-46.4, 168.3)],
  ),
  'across the date line': (
    const GeoPoint(-17.7, 178.1),
    const [GeoPoint(-21.1, -175.2), GeoPoint(21.3, -157.8)],
  ),
  'no answer': (null, _around(_berlin, 8, 20)),
};

({PlayerPinLayout layout, List<Offset> tips, Offset? correct}) _place(
  Size map,
  PlayerPinStyle style,
  MapReservedAreas reserved,
  GeoPoint? answer,
  List<GeoPoint> guesses,
) {
  final camera = fitPlayerCamera(
    map: map,
    correct: answer,
    guesses: guesses,
    padding: const EdgeInsets.all(48),
    style: style,
    reserved: reserved,
  );
  final points = unwrapPoints(answer, guesses);
  final all = [for (final p in points) projectOnResultCamera(p, camera, map)];
  final tips = answer == null ? all : all.sublist(1);
  return (
    tips: tips,
    correct: answer == null ? null : all.first,
    layout: placePlayerPins(
      map: map,
      style: style,
      correctTip: answer == null ? null : all.first,
      correctLabel: answer == null ? null : const Size(120, 32),
      reserved: reserved.rectsIn(map),
      pins: [
        for (final (i, t) in tips.indexed)
          PinToPlace(
            seat: i + 1,
            tip: t,
            label: const Size(130, 27),
            shortLabel: const Size(60, 27),
            isMe: i == tips.length - 1,
          ),
      ],
    ),
  );
}

double _shared(Rect a, Rect b) {
  final i = a.intersect(b);
  return i.width > 0 && i.height > 0 ? i.width * i.height : 0;
}

void main() {
  for (final MapEntry(key: mapName, value: (map, style, reserved))
      in _maps.entries) {
    for (final MapEntry(key: roundName, value: (answer, guesses))
        in _rounds.entries) {
      test('$mapName: $roundName', () {
        final p = _place(map, style, reserved, answer, guesses);
        final area = (Offset.zero & map).inflate(0.5);
        final taken = reserved.rectsIn(map);
        final me = guesses.length;
        final mine = p.layout.heads[me]!;

        expect(p.layout.heads.length, guesses.length);
        expect(area.expandToInclude(mine.box), area, reason: 'my pin');
        for (final r in taken) {
          expect(_shared(mine.box, r), lessThan(1), reason: 'my pin, $r');
        }
        final myLabel = p.layout.labels[me];
        expect(myLabel, isNotNull);
        expect(area.expandToInclude(myLabel!.rect), area);

        if (p.correct case final tip?) {
          final right = Rect.fromLTWH(
            tip.dx - style.correct.width / 2,
            tip.dy - style.correct.height,
            style.correct.width,
            style.correct.height,
          );
          expect(area.expandToInclude(right), area, reason: 'right place');
          for (final r in taken) {
            expect(_shared(right, r), lessThan(1), reason: 'right place, $r');
          }
          for (final h in p.layout.heads.values) {
            expect(
              _shared(h.box, right),
              lessThan(h.box.width * h.box.height * 0.16),
            );
          }
          expect(area.expandToInclude(p.layout.correctLabel!), area);
        }

        // Every avatar can be told apart.
        final boxes = [for (final h in p.layout.heads.values) h.box];
        for (var i = 0; i < boxes.length; i++) {
          for (var j = 0; j < i; j++) {
            expect(
              _shared(boxes[i], boxes[j]),
              lessThan(style.diameter * style.diameter * 0.55),
              reason: 'avatars ${i + 1} and ${j + 1}',
            );
          }
        }
        // The labels of the others touch nothing.
        for (final MapEntry(key: seat, value: l) in p.layout.labels.entries) {
          if (seat == me) continue;
          for (final b in boxes) {
            expect(_shared(l.rect, b), lessThan(1));
          }
          // Nobody else's avatar is nearer: it cannot be misread.
          double gap(Rect b) => [
            0.0,
            b.left - l.rect.right,
            l.rect.left - b.right,
            b.top - l.rect.bottom,
            l.rect.top - b.bottom,
          ].reduce(math.max);
          final own = gap(p.layout.heads[seat]!.box);
          expect(boxes.map(gap).reduce(math.min), closeTo(own, 0.001));
          for (final MapEntry(key: other, value: o)
              in p.layout.labels.entries) {
            if (other != seat) expect(_shared(l.rect, o.rect), lessThan(1));
          }
        }
      });
    }
  }

  test('a pin with room stays over its point, one without is moved', () {
    final (map, style, reserved) = _maps['desktop']!;
    final apart = _place(map, style, reserved, _berlin, const [
      GeoPoint(41, 29),
      GeoPoint(40.4, -3.7),
    ]);
    expect(apart.layout.heads.values.any((h) => h.moved), isFalse);
    expect(apart.layout.labels.values.any((l) => l.short), isFalse);
    expect(
      apart.layout.heads[1]!.box.bottomCenter,
      within(distance: 0.01, from: apart.tips[0]),
    );

    final same = _place(
      map,
      style,
      reserved,
      _berlin,
      List.filled(3, const GeoPoint(41, 29)),
    );
    // Mine is the one that keeps its place.
    expect(same.layout.heads[3]!.moved, isFalse);
    expect(same.layout.heads[1]!.moved, isTrue);
    expect(same.layout.heads[2]!.moved, isTrue);
  });

  test('without players the overlay is the one of a single player', () {
    const guess = GuessMapOverlay(guess: _berlin);
    expect(guess.players, isEmpty);
    expect(guess.isResult, isFalse);
    expect(
      buildMapOverlay(
        selected: _berlin,
        result: const WhereResult(correct: GeoPoint(41, 29)),
      ).players,
      isEmpty,
    );
    expect(
      const GuessMapOverlay(
        players: [
          PlayerPin(seat: 1, point: _berlin, avatarId: 1, label: 'Ada'),
        ],
      ).isResult,
      isTrue,
    );
  });
}
