import 'package:flutter/widgets.dart';

/// "Galata Köprüsü · 1870–1879" (A12.3): the place wraps like normal text,
/// the year (or year range) is one unbreakable piece: when it does not fit
/// at the end of the line it moves down whole, never split at its dash or
/// its no-break spaces. Without a [place] only the years are shown.
class PlaceYearText extends StatelessWidget {
  const PlaceYearText({
    super.key,
    required this.place,
    required this.years,
    required this.style,
    this.maxLines,
    this.overflow,
    this.yearsKey,
  });

  final String? place;

  /// null = the place already names the year (A12.4b).
  final String? years;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow? overflow;

  /// Key of the inner years [Text] (tests).
  final Key? yearsKey;

  /// Plain text of the whole line ("place · years"), for Semantics.
  static String plain(String? place, String? years) =>
      [if (place != null && place.isNotEmpty) place, ?years].join(' · ');

  @override
  Widget build(BuildContext context) {
    final p = place;
    final y = years;
    if (y == null) {
      return Text(
        p ?? '',
        style: style,
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    final yearsText = Text(
      y,
      key: yearsKey,
      style: style,
      maxLines: 1,
      softWrap: false,
    );
    if (p == null || p.isEmpty) {
      return Semantics(label: y, excludeSemantics: true, child: yearsText);
    }
    return Semantics(
      label: plain(p, y),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: '$p · '),
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: yearsText,
            ),
          ],
        ),
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}
