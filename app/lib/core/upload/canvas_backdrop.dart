/// Paints the white backdrop under an image on an opaque canvas (A8.3c).
///
/// The upload canvas has no alpha channel, so transparent PNG pixels would
/// come out black; a white fill first flattens them onto white. Kept free of
/// browser types so the order (fill, then draw) is unit-testable.
void drawOnWhite({
  required void Function(String color) setFillColor,
  required void Function(int x, int y, int width, int height) fillRect,
  required void Function() draw,
  required int width,
  required int height,
}) {
  setFillColor(whiteBackdropColor);
  fillRect(0, 0, width, height);
  draw();
}

const String whiteBackdropColor = '#ffffff';
