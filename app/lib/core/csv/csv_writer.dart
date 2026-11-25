import 'dart:convert';

/// Writes CSV text (RFC 4180, CRLF line breaks) for [records].
///
/// [guardFormulas] prefixes a cell that starts with `=`, `+`, `-` or `@`
/// (or a tab / carriage return) with `'` so a spreadsheet never runs it.
String writeCsv(List<List<String>> records, {bool guardFormulas = true}) {
  final out = StringBuffer();
  for (final record in records) {
    out.write(record.map((c) => _cell(c, guardFormulas)).join(','));
    out.write('\r\n');
  }
  return out.toString();
}

String _cell(String raw, bool guard) {
  var value = raw;
  if (guard && value.isNotEmpty && '=+-@\t\r'.contains(value[0])) {
    value = "'$value";
  }
  final needsQuotes =
      value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r');
  return needsQuotes ? '"${value.replaceAll('"', '""')}"' : value;
}

/// Bytes of [text] as UTF-8 with a byte order mark (Excel reads Turkish
/// characters correctly only with it).
List<int> utf8WithBom(String text) => [0xEF, 0xBB, 0xBF, ...utf8.encode(text)];
