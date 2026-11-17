/// Columns of a hint grid for a width (A5.4): three when each card keeps at
/// least [hintMinTileWidth], else two, else one; never more than [count].
/// The guess screen's hint block and the round result's hint card use the
/// same rule, so the text is never squeezed into a sliver.
const double hintMinTileWidth = 190;
const double hintGridGap = 10;

int hintColumns(double width, int count) {
  var columns = 3;
  while (columns > 1 &&
      (width - hintGridGap * (columns - 1)) / columns < hintMinTileWidth) {
    columns--;
  }
  if (count < 1) return 1;
  return columns < count ? columns : count;
}
