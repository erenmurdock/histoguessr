import '../../../core/csv/csv_writer.dart';
import 'bulk_columns.dart';
import 'bulk_models.dart';

/// The blank template (A8.4): the header row and one example row whose values
/// are obviously fake. Years are astronomical: 1 BC = 0, 500 BC = -499.
String buildBulkTemplate() {
  const sample = <String, String>{
    'file': 'ORNEK_gorsel.jpg',
    'internal_title': 'ÖRNEK – silin',
    'kind': 'real',
    'era': 'modern',
    'region': 'europe',
    'country_code': 'DE',
    'year_min': '1923',
    'year_max': '1923',
    'lat': '52.52',
    'lng': '13.405',
    'acceptance_radius_km': '5',
    'location_label_tr': 'ÖRNEK yer',
    'location_label_en': 'SAMPLE place',
    'result_title_tr': 'ÖRNEK başlık',
    'result_title_en': 'SAMPLE title',
    'source_url': 'https://example.com/ornek',
    'source_name': 'ÖRNEK arşiv',
    'author': 'ÖRNEK yazar',
    'license': 'CC BY 4.0',
    'theme_tags': 'ornek|sahte',
    'notes': 'Bu satır sahte bir örnektir; silin.',
  };
  return writeCsv([
    bulkColumns,
    [for (final c in bulkColumns) sample[c] ?? ''],
  ], guardFormulas: false);
}

/// The result report: one line per row, no answer values. [stopCode] is why
/// the run stopped early (rows that never ran carry it).
String buildBulkReport(List<BulkRow> rows, {String? stopCode}) {
  final out = <List<String>>[
    ['row', 'file', 'status', 'image_id', 'error_code', 'note'],
  ];
  for (final r in rows) {
    final String status;
    var code = '';
    switch (r.run) {
      case BulkRun.done:
        status = 'added';
      case BulkRun.failed:
        status = 'failed';
        code = r.failure?.code ?? 'unknown';
      case BulkRun.skipped:
        status = 'skipped';
      case BulkRun.running:
      case BulkRun.pending:
        if (r.errors.isNotEmpty) {
          status = 'not_run';
          code = 'validation';
        } else if (!r.selected) {
          status = 'skipped';
        } else {
          status = 'not_run';
          code = stopCode ?? '';
        }
    }
    out.add([
      '${r.number}',
      r.fileName,
      status,
      r.imageId ?? '',
      code,
      r.orphan ? 'orphan_upload' : '',
    ]);
  }
  return writeCsv(out);
}
