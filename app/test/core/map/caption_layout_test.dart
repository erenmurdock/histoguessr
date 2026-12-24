import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/caption_layout.dart';

/// Result map captions (A12.2): near, far and edge pins never put a caption
/// on a map button, the attribution, a pin or another caption.
void main() {
  // A result map card as on a 1440×900 desktop, and the buttons of
  // `WhereMapBox` (enlarge top left, zoom column top right) plus the
  // attribution line.
  const map = Size(400, 260);
  const reserved = MapReservedAreas(
    topLeft: Size(52, 52),
    topRight: Size(52, 104),
    bottom: 34,
  );
  const guessSize = Size(150, 26);
  const correctSize = Size(170, 26);
  const distanceSize = Size(80, 26);

  ResultCaptionLayout place(Offset guess, Offset correct, {Size size = map}) =>
      placeResultCaptions(
        map: size,
        guessPin: guess,
        guessCaption: guessSize,
        correctPin: correct,
        correctCaption: correctSize,
        distanceAt: Offset.lerp(guess, correct, 0.5),
        distanceCaption: distanceSize,
        reserved: reserved.rectsIn(size),
      );

  void expectClean(
    ResultCaptionLayout layout,
    Offset guess,
    Offset correct, {
    Size size = map,
  }) {
    expect(
      layout.clean,
      isTrue,
      reason:
          'no clean arrangement for $guess $correct in $size: ${layout.rects}',
    );
    final rects = layout.rects;
    expect(rects, hasLength(3));
    final areas = reserved.rectsIn(size);
    final pins = [resultPinRect(guess), resultPinRect(correct)];
    for (final r in rects) {
      expect(
        (Offset.zero & size).contains(r.topLeft) &&
            r.right <= size.width + 1e-6 &&
            r.bottom <= size.height + 1e-6,
        isTrue,
        reason: '$r leaves the map',
      );
      for (final a in areas) {
        expect(r.overlaps(a), isFalse, reason: '$r covers button area $a');
      }
      for (final p in pins) {
        expect(r.overlaps(p), isFalse, reason: '$r covers pin $p');
      }
    }
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(
          rects[i].overlaps(rects[j]),
          isFalse,
          reason: '${rects[i]} overlaps ${rects[j]}',
        );
      }
    }
  }

  test('far apart: both captions stay above their pins', () {
    const guess = Offset(90, 200);
    const correct = Offset(320, 120);
    final layout = place(guess, correct);
    expectClean(layout, guess, correct);
    expect(layout.correct!.side, CaptionSide.above);
    expect(layout.guess!.side, CaptionSide.above);
  });

  test('very close: captions move apart instead of stacking', () {
    const guess = Offset(200, 150);
    const correct = Offset(206, 154);
    final layout = place(guess, correct);
    expectClean(layout, guess, correct);
    expect(layout.guess!.side, isNot(layout.correct!.side));
  });

  test('same point', () {
    const p = Offset(200, 160);
    expectClean(place(p, p), p, p);
  });

  test('pins under the top corners keep captions off the buttons', () {
    const guess = Offset(40, 60);
    const correct = Offset(370, 70);
    final layout = place(guess, correct);
    expectClean(layout, guess, correct);
    expect(layout.guess!.side, isNot(CaptionSide.above));
  });

  test('pins near the bottom keep captions off the attribution', () {
    const guess = Offset(60, 222);
    const correct = Offset(340, 220);
    expectClean(place(guess, correct), guess, correct);
  });

  test('pins at the left and right edges', () {
    const guess = Offset(8, 150);
    const correct = Offset(392, 150);
    expectClean(place(guess, correct), guess, correct);
  });

  test('vertical neighbours', () {
    const guess = Offset(200, 120);
    const correct = Offset(200, 170);
    expectClean(place(guess, correct), guess, correct);
  });

  // Where the camera fit puts the pins: `resultFitPadding` (half the widest
  // caption on the sides, pin + caption above, the zoom column on the right,
  // the attribution below; 12 px margin), each side capped at 35 % of the
  // map like `GuessMapConfig.clampFitPadding`.
  Rect fitted(Size size) {
    const margin = 12.0;
    const half = 170 / 2;
    final left = half + margin;
    const top = 40 + 6 + 26 + margin;
    final right = (half > 52 ? half : 52) + margin;
    const bottom = 34 + margin;
    double cap(double v, double side) => v < side * 0.35 ? v : side * 0.35;
    return Rect.fromLTRB(
      cap(left, size.width),
      cap(top, size.height),
      size.width - cap(right, size.width),
      size.height - cap(bottom, size.height),
    );
  }

  void sweep(Size size, Offset Function(Offset) partner) {
    final area = fitted(size);
    for (var x = area.left; x <= area.right; x += area.width / 6) {
      for (var y = area.top; y <= area.bottom; y += area.height / 5) {
        final guess = Offset(x, y);
        final correct = partner(guess);
        if (!area.inflate(0.5).contains(correct)) continue;
        expectClean(
          place(guess, correct, size: size),
          guess,
          correct,
          size: size,
        );
      }
    }
  }

  test('near pairs anywhere the camera can put them', () {
    sweep(map, (g) => g + const Offset(10, -6));
    sweep(map, (g) => g + const Offset(-4, 3));
    sweep(map, (g) => g + const Offset(0, 24));
  });

  test('far pairs anywhere the camera can put them', () {
    final area = fitted(map);
    sweep(map, (g) => Offset(area.right + area.left - g.dx, area.bottom));
    sweep(map, (g) => Offset(area.right + area.left - g.dx, area.top));
  });

  test('near pairs on a phone-sized map', () {
    const phone = Size(358, 190);
    sweep(phone, (g) => g + const Offset(10, -6));
    sweep(phone, (g) => g + const Offset(0, 20));
  });

  test('a phone-sized map', () {
    const phone = Size(358, 190);
    const guess = Offset(120, 110);
    const correct = Offset(150, 100);
    expectClean(
      place(guess, correct, size: phone),
      guess,
      correct,
      size: phone,
    );
  });

  test('missing captions are simply left out', () {
    final layout = placeResultCaptions(
      map: map,
      correctPin: const Offset(200, 150),
      correctCaption: correctSize,
      reserved: reserved.rectsIn(map),
    );
    expect(layout.guess, isNull);
    expect(layout.distance, isNull);
    expect(layout.correct!.side, CaptionSide.above);
    expect(layout.clean, isTrue);
  });

  test('offset is relative to the anchor', () {
    const tip = Offset(200, 150);
    final layout = placeResultCaptions(
      map: map,
      correctPin: tip,
      correctCaption: correctSize,
    );
    final offset = layout.correct!.offsetFrom(tip);
    expect(offset.dx, 0);
    expect(offset.dy, -(40 + 6 + 13));
  });
}
