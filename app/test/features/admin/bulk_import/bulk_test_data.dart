import 'dart:ui';

import 'package:histoguessr/core/csv/csv_writer.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_columns.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_row_mapper.dart';
import 'package:histoguessr/l10n/app_localizations.dart';
import 'package:histoguessr/l10n/play_setup_l10n.dart';

const eraIds = [
  'ancient',
  'medieval',
  'early_modern',
  'nineteenth_century',
  'early_twentieth',
  'modern',
];
const regionIds = [
  'turkey',
  'europe',
  'middle_east',
  'asia',
  'africa',
  'americas',
  'oceania',
];

/// The era and region tables the way the controller builds them.
BulkLookup testLookup() {
  final tr = lookupAppLocalizations(const Locale('tr'));
  final en = lookupAppLocalizations(const Locale('en'));
  return BulkLookup.build(
    eraIds: eraIds,
    regionIds: regionIds,
    eraNames: [tr.eraName, en.eraName],
    regionNames: [(id) => tr.regionName(id), (id) => en.regionName(id)],
  );
}

/// A complete real-photo row (all required answer pieces, no extras).
Map<String, String> realRow({String file = 'a.jpg', String title = 'Galata'}) =>
    {
      'file': file,
      'internal_title': title,
      'kind': 'real',
      'era': 'nineteenth_century',
      'region': 'turkey',
      'country_code': 'TR',
      'year_min': '1903',
      'year_max': '1907',
      'lat': '41.02',
      'lng': '28.97',
      'acceptance_radius_km': '2',
      'location_label_tr': 'İstanbul',
      'location_label_en': 'Istanbul',
      'result_title_tr': 'Galata Köprüsü',
      'result_title_en': 'Galata Bridge',
      'source_url': 'https://example.org/a',
      'author': 'Yazar',
      'license': 'CC BY 4.0',
    };

/// A complete AI row.
Map<String, String> aiRow({String file = 'ai.png', String title = 'Yapay'}) => {
  'file': file,
  'internal_title': title,
  'kind': 'ai',
  'era': 'ancient',
  'region': 'europe',
  'country_code': 'IT',
  'year_min': '-499',
  'year_max': '-450',
  'lat': '41.9',
  'lng': '12.5',
  'acceptance_radius_km': '5',
  'location_label_tr': 'Roma',
  'location_label_en': 'Rome',
  'result_title_tr': 'Forum',
  'result_title_en': 'Forum',
  'ai_model': 'model-x',
  'ai_generated_on': '2026-01-02',
  'ai_prompt': 'a prompt',
  'ai_check_clothing': 'true',
  'ai_check_architecture': 'true',
  'ai_check_objects_text': 'true',
};

/// The CSV text for [rows], with [columns] as the header (default: all).
String csvOf(List<Map<String, String>> rows, {List<String>? columns}) {
  final header = columns ?? bulkColumns;
  return writeCsv([
    header,
    for (final r in rows) [for (final c in header) r[c] ?? ''],
  ], guardFormulas: false);
}
