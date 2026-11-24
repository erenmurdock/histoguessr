import '../../../core/map/geo_point.dart';
import 'image_form_state.dart';

/// The pieces of the answer row the server needs together (A8.3c-2a): all of
/// them have to be filled and valid before the answer part is sent.
enum AnswerPart {
  yearMin,
  yearMax,
  latitude,
  longitude,
  radius,
  locationLabelTr,
  locationLabelEn,
  resultTitleTr,
  resultTitleEn,
  sourceUrl,
  author,
  license,

  /// AI model, prompt and date: come with A8.3c-2b; until then the answer of
  /// a NEW AI image cannot be written from the panel.
  aiFields,
}

/// The pin the fields describe; null unless both are valid coordinates.
GeoPoint? pinOf(ImageFormValues v) {
  final lat = parseDecimal(v.lat);
  final lng = parseDecimal(v.lng);
  if (lat == null || lng == null) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  return GeoPoint(lat, lng);
}

/// A coordinate as the inputs show it after a map click (5 decimals, about
/// one metre).
String formatCoordinateInput(double v) {
  final s = v.toStringAsFixed(5);
  // "-0.00000" would be a confusing value to read back.
  return s.startsWith('-') && double.parse(s) == 0 ? s.substring(1) : s;
}

bool _yearOk(String raw) {
  final y = parseYear(raw);
  return y != null && y >= -9999 && y <= 2100;
}

bool _textOk(String raw, int max) {
  final t = raw.trim();
  return t.isNotEmpty && t.length <= max;
}

/// The required answer pieces that are empty or invalid. [hasServerAnswer]:
/// the stored image already has an answer row (an AI image's model, prompt and
/// date then stay on the server and are not asked for).
List<AnswerPart> missingAnswerParts(
  ImageFormValues v, {
  required bool hasServerAnswer,
}) {
  final issues = checkImageForm(v);
  final out = <AnswerPart>[];
  final minOk = _yearOk(v.yearMin);
  final maxOk = _yearOk(v.yearMax);
  final orderBad = issues[ImageFormField.years] == ImageFormIssue.yearOrder;
  if (!minOk || orderBad) out.add(AnswerPart.yearMin);
  if (!maxOk || orderBad) out.add(AnswerPart.yearMax);
  if (issues.containsKey(ImageFormField.latitude) || v.lat.trim().isEmpty) {
    out.add(AnswerPart.latitude);
  }
  if (issues.containsKey(ImageFormField.longitude) || v.lng.trim().isEmpty) {
    out.add(AnswerPart.longitude);
  }
  if (issues.containsKey(ImageFormField.radius) || v.radius.trim().isEmpty) {
    out.add(AnswerPart.radius);
  }
  if (!_textOk(v.locationLabelTr, 200)) out.add(AnswerPart.locationLabelTr);
  if (!_textOk(v.locationLabelEn, 200)) out.add(AnswerPart.locationLabelEn);
  if (!_textOk(v.resultTitleTr, 200)) out.add(AnswerPart.resultTitleTr);
  if (!_textOk(v.resultTitleEn, 200)) out.add(AnswerPart.resultTitleEn);
  if (v.isAi) {
    if (!hasServerAnswer) out.add(AnswerPart.aiFields);
  } else {
    if (v.sourceUrl.trim().isEmpty ||
        issues.containsKey(ImageFormField.sourceUrl)) {
      out.add(AnswerPart.sourceUrl);
    }
    if (!_textOk(v.author, 300)) out.add(AnswerPart.author);
    if (!_textOk(v.license, 100)) out.add(AnswerPart.license);
  }
  return out;
}

/// What the answer part of a save does.
class AnswerPlan {
  const AnswerPlan({required this.fields, required this.missing});

  /// The answer keys to send (empty = send no answer).
  final Map<String, Object?> fields;

  /// What blocks the answer part; empty when it is complete.
  final List<AnswerPart> missing;

  bool get send => fields.isNotEmpty;
}

/// The answer part of "Save as draft" (the rule of A8.3c-2a):
/// - answer incomplete or invalid: nothing of it is sent, the typed values
///   stay in the form and [AnswerPlan.missing] says what is left;
/// - complete, stored image without an answer row (or a new image): every
///   answer key goes along (the server writes the row only as a whole);
/// - complete, stored answer row: only the changed keys (the server merges).
AnswerPlan planAnswer(
  ImageFormValues values,
  ImageFormValues base, {
  required bool hasServerAnswer,
}) {
  final missing = missingAnswerParts(values, hasServerAnswer: hasServerAnswer);
  if (missing.isNotEmpty) return AnswerPlan(fields: const {}, missing: missing);
  if (!hasServerAnswer) {
    // A new row: every key with a value (an empty optional one stays out).
    return AnswerPlan(
      fields: {
        for (final e in values.answerView.entries)
          if (e.value != null) e.key: e.value,
      },
      missing: const [],
    );
  }
  return AnswerPlan(fields: values.answerChanges(base), missing: const []);
}
