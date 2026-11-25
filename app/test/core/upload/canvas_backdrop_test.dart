import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/upload/canvas_backdrop.dart';

void main() {
  test(
    'transparent pixels land on white: fill the whole canvas, then draw',
    () {
      final calls = <String>[];
      drawOnWhite(
        setFillColor: (c) => calls.add('color:$c'),
        fillRect: (x, y, w, h) => calls.add('rect:$x,$y,$w,$h'),
        draw: () => calls.add('draw'),
        width: 1600,
        height: 1067,
      );
      expect(calls, ['color:#ffffff', 'rect:0,0,1600,1067', 'draw']);
    },
  );
}
