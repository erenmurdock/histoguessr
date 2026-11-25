import '../../../core/api/models/admin_models.dart';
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

  /// AI model, prompt and generation day (AI images only).
  aiModel,
  aiPrompt,
  aiDate,
}

/// Optional answer pieces that are filled but invalid (A8.3c-2b). They block
/// the answer part like a missing piece does, with a reason of their own.
enum InvalidPart { story, storyUrl, tags, hints }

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

/// The required answer pieces that are empty or invalid. [hasServerAnswer] is
/// kept for the callers; every piece is asked for from the form since the AI
/// details are in it (A8.3c-2b).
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
    if (!_textOk(v.aiModel, aiModelMax)) out.add(AnswerPart.aiModel);
    if (!_textOk(v.aiPrompt, aiPromptMax)) out.add(AnswerPart.aiPrompt);
    if (v.aiGeneratedOn.trim().isEmpty ||
        issues.containsKey(ImageFormField.aiDate)) {
      out.add(AnswerPart.aiDate);
    }
  } else {
    if (v.sourceUrl.trim().isEmpty ||
        issues.containsKey(ImageFormField.sourceUrl)) {
      out.add(AnswerPart.sourceUrl);
    }
    if (!_textOk(v.author, 300)) out.add(AnswerPart.author);
    if (!_textOk(v.license, 100) ||
        issues.containsKey(ImageFormField.license)) {
      out.add(AnswerPart.license);
    }
  }
  return out;
}

/// The optional answer pieces that hold something invalid.
List<InvalidPart> invalidOptionalParts(ImageFormValues v) {
  final issues = checkImageForm(v);
  return [
    if (issues.containsKey(ImageFormField.story)) InvalidPart.story,
    if (issues.containsKey(ImageFormField.storyUrl)) InvalidPart.storyUrl,
    if (issues.containsKey(ImageFormField.tags)) InvalidPart.tags,
    if (issues.containsKey(ImageFormField.hints)) InvalidPart.hints,
  ];
}

/// What the answer part of a save does.
class AnswerPlan {
  const AnswerPlan({
    required this.fields,
    required this.missing,
    this.invalid = const [],
  });

  /// The answer keys to send (empty = send no answer).
  final Map<String, Object?> fields;

  /// What blocks the answer part; empty when it is complete.
  final List<AnswerPart> missing;

  /// Optional pieces (story, story link, tags, hints) that are filled but
  /// invalid: they block the answer part too, and the page says which.
  final List<InvalidPart> invalid;

  bool get send => fields.isNotEmpty;
}

/// The answer part of "Save as draft" (the rule of A8.3c-2a, widened in
/// A8.3c-2b to the AI details, story, tags and hint cards):
/// - answer incomplete, or an optional piece invalid: nothing of it is sent,
///   the typed values stay in the form ([AnswerPlan.missing] and
///   [AnswerPlan.invalid] say why);
/// - complete, stored image without an answer row (or a new image): every
///   answer key with a value goes along, with the hint cards if there are any
///   (the server writes the row, then the hints);
/// - complete, stored answer row: only the changed keys, and the hint cards
///   (all of them, the server replaces the set) when they changed.
AnswerPlan planAnswer(
  ImageFormValues values,
  ImageFormValues base, {
  required bool hasServerAnswer,
}) {
  final missing = missingAnswerParts(values, hasServerAnswer: hasServerAnswer);
  final invalid = invalidOptionalParts(values);
  if (missing.isNotEmpty || invalid.isNotEmpty) {
    return AnswerPlan(fields: const {}, missing: missing, invalid: invalid);
  }
  final fields = <String, Object?>{};
  if (!hasServerAnswer) {
    // A new row: every key with a value (an empty optional one stays out).
    for (final e in values.answerView.entries) {
      final v = e.value;
      if (v != null && !(v is List && v.isEmpty)) fields[e.key] = v;
    }
    if (values.hintInputs.isNotEmpty) {
      fields['hints'] = AdminImageFields.hintsJson(values.hintInputs);
    }
  } else {
    fields.addAll(values.answerChanges(base));
    if (values.hintsDiffer(base)) {
      fields['hints'] = AdminImageFields.hintsJson(values.hintInputs);
    }
  }
  return AnswerPlan(fields: fields, missing: const []);
}
