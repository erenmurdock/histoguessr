/// A CSV file that could not be read (A8.4).
class CsvFormatException implements Exception {
  const CsvFormatException(this.code, {this.line});

  /// `unterminated_quote` | `stray_quote`.
  final String code;

  /// 1-based line (record start) of the problem, when known.
  final int? line;

  @override
  String toString() => 'CsvFormatException($code, line: $line)';
}

/// Parses RFC 4180 style CSV (pure Dart, no package).
///
/// - comma separated, `"` quotes with `""` as an escaped quote;
/// - a quoted field may hold commas and line breaks (CRLF, LF or CR);
/// - a leading UTF-8 byte order mark is dropped;
/// - a final line break does not start another record;
/// - records made only of one empty cell (blank lines) are skipped.
///
/// Throws [CsvFormatException] for a quote that never closes or one that
/// appears in the middle of an unquoted field.
List<List<String>> parseCsv(String input) {
  var text = input;
  if (text.isNotEmpty && text.codeUnitAt(0) == 0xFEFF) {
    text = text.substring(1);
  }
  final records = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;
  var cellWasQuoted = false;
  var line = 1;
  var recordLine = 1;
  var i = 0;
  final n = text.length;

  void endCell() {
    row.add(cell.toString());
    cell.clear();
    cellWasQuoted = false;
  }

  void endRecord() {
    endCell();
    final blank = row.length == 1 && row[0].isEmpty;
    if (!blank) records.add(row);
    row = <String>[];
  }

  while (i < n) {
    final c = text[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < n && text[i + 1] == '"') {
          cell.write('"');
          i += 2;
          continue;
        }
        inQuotes = false;
        i++;
        continue;
      }
      if (c == '\n') line++;
      if (c == '\r') {
        // Keep the line break as typed, count CRLF once.
        if (i + 1 < n && text[i + 1] == '\n') {
          cell.write('\r\n');
          i += 2;
        } else {
          cell.write('\r');
          i++;
        }
        line++;
        continue;
      }
      cell.write(c);
      i++;
      continue;
    }
    switch (c) {
      case '"':
        if (cell.isEmpty && !cellWasQuoted) {
          inQuotes = true;
          cellWasQuoted = true;
          i++;
        } else {
          throw CsvFormatException('stray_quote', line: line);
        }
      case ',':
        endCell();
        i++;
      case '\r':
        endRecord();
        i += (i + 1 < n && text[i + 1] == '\n') ? 2 : 1;
        line++;
        recordLine = line;
      case '\n':
        endRecord();
        i++;
        line++;
        recordLine = line;
      default:
        if (cellWasQuoted) {
          // Text after the closing quote of the same cell.
          throw CsvFormatException('stray_quote', line: line);
        }
        cell.write(c);
        i++;
    }
  }
  if (inQuotes) {
    throw CsvFormatException('unterminated_quote', line: recordLine);
  }
  if (cell.isNotEmpty || cellWasQuoted || row.isNotEmpty) endRecord();
  return records;
}
