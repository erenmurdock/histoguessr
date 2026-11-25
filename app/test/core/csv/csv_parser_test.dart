import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/csv/csv_parser.dart';
import 'package:histoguessr/core/csv/csv_writer.dart';

void main() {
  group('parseCsv', () {
    test('plain rows, CRLF and LF, no trailing line break', () {
      expect(parseCsv('a,b,c\r\n1,2,3\n4,5,6'), [
        ['a', 'b', 'c'],
        ['1', '2', '3'],
        ['4', '5', '6'],
      ]);
    });

    test('a final line break does not start another record', () {
      expect(parseCsv('a,b\n1,2\n'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
      expect(parseCsv('a,b\r\n1,2\r\n'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('quoted cells hold commas, quotes and line breaks', () {
      const text =
          'file,note\r\n'
          'a.jpg,"one, two"\r\n'
          'b.jpg,"say ""hi"""\r\n'
          'c.jpg,"line1\r\nline2"\r\n'
          'd.jpg,"x\ny"\r\n';
      expect(parseCsv(text), [
        ['file', 'note'],
        ['a.jpg', 'one, two'],
        ['b.jpg', 'say "hi"'],
        ['c.jpg', 'line1\r\nline2'],
        ['d.jpg', 'x\ny'],
      ]);
    });

    test('a lone CR is a record separator too', () {
      expect(parseCsv('a,b\r1,2'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('BOM is dropped, no BOM is fine', () {
      expect(parseCsv('﻿file,x\n1,2'), [
        ['file', 'x'],
        ['1', '2'],
      ]);
      expect(parseCsv('file,x\n1,2').first, ['file', 'x']);
    });

    test('empty cells stay empty, also at the end of a line', () {
      expect(parseCsv('a,,c\n,,\n1,2,'), [
        ['a', '', 'c'],
        ['', '', ''],
        ['1', '2', ''],
      ]);
    });

    test('blank lines are skipped, a quoted empty cell is not a record', () {
      expect(parseCsv('a,b\n\n1,2\n\n'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('Turkish characters and symbols survive', () {
      expect(parseCsv('başlık,yer\nÇağrı – İğne,Şişli'), [
        ['başlık', 'yer'],
        ['Çağrı – İğne', 'Şişli'],
      ]);
    });

    test('empty input has no records', () {
      expect(parseCsv(''), isEmpty);
      expect(parseCsv('﻿'), isEmpty);
    });

    test('an unclosed quote throws', () {
      expect(
        () => parseCsv('a,b\n1,"oops'),
        throwsA(
          isA<CsvFormatException>().having(
            (e) => e.code,
            'code',
            'unterminated_quote',
          ),
        ),
      );
    });

    test('a quote inside an unquoted cell, or text after a quote, throws', () {
      expect(() => parseCsv('a,b"c\n'), throwsA(isA<CsvFormatException>()));
      expect(() => parseCsv('"a"b,c\n'), throwsA(isA<CsvFormatException>()));
    });
  });

  group('writeCsv', () {
    test('quotes only what needs it and round-trips', () {
      final records = [
        ['a', 'b,c', 'd"e', 'f\ng', ''],
        ['Çağ', 'ş', '1', '2', '3'],
      ];
      final text = writeCsv(records);
      expect(text, contains('"b,c"'));
      expect(text, contains('"d""e"'));
      expect(parseCsv(text), [
        ['a', 'b,c', 'd"e', 'f\ng', ''],
        ['Çağ', 'ş', '1', '2', '3'],
      ]);
    });

    test('formula cells get a quote prefix, unless switched off', () {
      expect(
        writeCsv([
          ['=SUM(A1)', '+1', '-2', '@x', 'ok'],
        ]),
        "'=SUM(A1),'+1,'-2,'@x,ok\r\n",
      );
      expect(
        writeCsv([
          ['-499'],
        ], guardFormulas: false),
        '-499\r\n',
      );
    });

    test('utf8WithBom starts with the byte order mark', () {
      final bytes = utf8WithBom('ş');
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
      expect(bytes.skip(3), [0xC5, 0x9F]);
    });
  });
}
