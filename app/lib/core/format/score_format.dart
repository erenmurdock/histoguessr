import 'package:intl/intl.dart';

/// Score with a thousands separator for [languageCode] ("6.404" tr, "6,404"
/// en). NEVER for years: those are shown without a separator (year_scale.dart).
String formatScore(int score, String languageCode) =>
    NumberFormat.decimalPattern(languageCode).format(score);
