import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_columns.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_models.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_report.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_row_mapper.dart';
import 'package:histoguessr/features/admin/image_form/image_form_payload.dart';
import 'package:histoguessr/features/admin/image_form/image_form_state.dart';

import 'bulk_test_data.dart';

BulkDraft analyze(Map<String, String> cells) =>
    analyzeBulkRow(1, cells, testLookup());

bool hasKind(List<BulkIssue> list, BulkIssueKind k, [String? column]) =>
    list.any((i) => i.kind == k && (column == null || i.column == column));

bool hasForm(List<BulkIssue> list, ImageFormIssue f) =>
    list.any((i) => i.form == f);

void main() {
  group('columns and header', () {
    test('the template header is exactly the column list, in order', () {
      final header = buildBulkTemplate().split('\r\n').first;
      expect(header, bulkColumns.join(','));
      expect(
        header,
        startsWith(
          'file,internal_title,kind,era,region,country_code,year_min,year_max,',
        ),
      );
      expect(header, endsWith(',theme_tags,notes'));
    });

    test('the template example row is obviously fake and valid CSV', () {
      final csv = readBulkCsv(buildBulkTemplate(), testLookup());
      expect(csv.ok, isTrue);
      expect(csv.drafts, hasLength(1));
      final d = csv.drafts.single;
      expect(d.fileName, startsWith('ORNEK_'));
      expect(d.values.title, contains('ÖRNEK'));
      expect(d.values.sourceUrl, contains('example.com'));
      // The example only misses its file, nothing in the row is wrong.
      expect(d.errors, isEmpty);
      expect(d.plan.answerComplete, isTrue);
    });

    test(
      'column order is free, unknown columns are reported, notes ignored',
      () {
        final text = csvOf(
          [
            {...realRow(), 'notes': 'free text', 'colour': 'red'},
          ],
          columns: [
            'license',
            'author',
            'source_url',
            'result_title_en',
            'result_title_tr',
            'location_label_en',
            'location_label_tr',
            'acceptance_radius_km',
            'lng',
            'lat',
            'year_max',
            'year_min',
            'country_code',
            'region',
            'era',
            'kind',
            'internal_title',
            'file',
            'notes',
            'Colour ',
          ],
        );
        final csv = readBulkCsv(text, testLookup());
        expect(csv.ok, isTrue);
        expect(csv.unknownColumns, ['colour']);
        expect(csv.drafts.single.errors, isEmpty);
        expect(csv.drafts.single.plan.answerComplete, isTrue);
      },
    );

    test('header cells are trimmed and case-insensitive', () {
      final csv = readBulkCsv(
        ' FILE ,Internal_Title,KIND,Era,REGION,Country_Code\n'
        'a.jpg,T,real,modern,europe,DE\n',
        testLookup(),
      );
      expect(csv.ok, isTrue);
      expect(csv.drafts.single.fileName, 'a.jpg');
      expect(csv.drafts.single.values.eraId, 'modern');
    });

    test('file problems', () {
      final lookup = testLookup();
      expect(readBulkCsv('', lookup).problems, [BulkFileProblem.noHeader]);
      expect(readBulkCsv('internal_title,kind\nx,real\n', lookup).problems, [
        BulkFileProblem.fileColumnMissing,
      ]);
      expect(readBulkCsv('file,file\na,b\n', lookup).problems, [
        BulkFileProblem.duplicateColumn,
      ]);
      expect(readBulkCsv('file,kind\n', lookup).problems, [
        BulkFileProblem.noRows,
      ]);
      expect(readBulkCsv('file,kind\n"oops', lookup).problems, [
        BulkFileProblem.malformed,
      ]);
      final many = 'file\n${List.generate(101, (i) => 'f$i.jpg').join('\n')}\n';
      expect(readBulkCsv(many, lookup).problems, [BulkFileProblem.tooManyRows]);
      final hundred =
          'file\n${List.generate(100, (i) => 'f$i.jpg').join('\n')}\n';
      expect(readBulkCsv(hundred, lookup).problems, isEmpty);
    });

    test('a BOM, quoted multi-line cells and Turkish text are read', () {
      final text =
          '﻿${csvOf([
            {...realRow(title: 'Çağ, "şişli"'), 'story_tr': 'bir\nçok\r\nsatır'},
          ])}';
      final d = readBulkCsv(text, testLookup()).drafts.single;
      expect(d.values.title, 'Çağ, "şişli"');
      expect(d.values.storyTr, 'bir\nçok\r\nsatır');
    });

    test('short rows are padded with empty cells', () {
      final d = readBulkCsv(
        'file,kind,era\na.jpg,real\n',
        testLookup(),
      ).drafts.single;
      expect(d.values.eraId, isNull);
    });
  });

  group('era and region values', () {
    test('database ids, Turkish and English names, any case or accent', () {
      final l = testLookup();
      expect(l.era('medieval'), 'medieval');
      expect(l.era('Orta Çağ'), 'medieval');
      expect(l.era('orta cag'), 'medieval');
      expect(l.era('ORTA ÇAĞ'), 'medieval');
      expect(l.era('Middle Ages'), 'medieval');
      expect(l.era('early_modern'), 'early_modern');
      expect(l.era('Early Modern'), 'early_modern');
      expect(l.era('erken modern'), 'early_modern');
      expect(l.era('19. yüzyıl'), 'nineteenth_century');
      expect(l.era('19th century'), 'nineteenth_century');
      expect(l.era('1900–1950'), 'early_twentieth');
      expect(l.era('1950-today'), 'modern');
      expect(l.era('modern'), 'modern');
      expect(l.region('Türkiye'), 'turkey');
      expect(l.region('turkiye'), 'turkey');
      expect(l.region('Orta Doğu'), 'middle_east');
      expect(l.region('Middle East'), 'middle_east');
      expect(l.region('middle_east'), 'middle_east');
      expect(l.region('Avrupa'), 'europe');
      expect(l.era('nonsense'), isNull);
      expect(l.region(''), isNull);
    });

    test(
      'an unknown value is an error with its own text, not a double one',
      () {
        final d = analyze({...realRow(), 'era': 'Bronze', 'region': 'Mars'});
        expect(hasKind(d.errors, BulkIssueKind.unknownEra, 'era'), isTrue);
        expect(
          hasKind(d.errors, BulkIssueKind.unknownRegion, 'region'),
          isTrue,
        );
        expect(hasForm(d.errors, ImageFormIssue.eraRequired), isFalse);
        expect(hasForm(d.errors, ImageFormIssue.regionRequired), isFalse);
      },
    );

    test('an empty era / region is the form\'s "required"', () {
      final d = analyze({...realRow(), 'era': '', 'region': ''});
      expect(hasForm(d.errors, ImageFormIssue.eraRequired), isTrue);
      expect(hasForm(d.errors, ImageFormIssue.regionRequired), isTrue);
    });
  });

  group('values', () {
    test('kind must be real or ai, in any case', () {
      expect(analyze({...realRow(), 'kind': 'REAL'}).errors, isEmpty);
      expect(analyze({...aiRow(), 'kind': ' Ai '}).errors, isEmpty);
      expect(
        hasKind(
          analyze({...realRow(), 'kind': 'photo'}).errors,
          BulkIssueKind.invalidKind,
        ),
        isTrue,
      );
      expect(
        hasKind(
          analyze({...realRow(), 'kind': ''}).errors,
          BulkIssueKind.invalidKind,
        ),
        isTrue,
      );
    });

    test('country code is upper-cased; TR needs region turkey', () {
      final d = analyze({...realRow(), 'country_code': ' tr '});
      expect(d.values.countryCode, 'TR');
      expect(d.errors, isEmpty);
      final bad = analyze({...realRow(), 'region': 'europe'});
      expect(hasForm(bad.errors, ImageFormIssue.countryRegion), isTrue);
    });

    test('boolean cells: true/false/1/0/yes/no/evet/hayır/empty', () {
      for (final v in ['true', '1', 'yes', 'evet', 'TRUE', ' Evet ']) {
        expect(
          analyze({...aiRow(), 'ai_check_clothing': v}).values.aiClothing,
          isTrue,
          reason: v,
        );
      }
      for (final v in ['false', '0', 'no', 'hayır', 'hayir', '']) {
        expect(
          analyze({...aiRow(), 'ai_check_clothing': v}).values.aiClothing,
          isFalse,
          reason: v,
        );
      }
      final d = analyze({...aiRow(), 'ai_check_architecture': 'maybe'});
      expect(
        hasKind(
          d.errors,
          BulkIssueKind.invalidBoolean,
          'ai_check_architecture',
        ),
        isTrue,
      );
    });

    test('hint columns fill the three cards', () {
      final d = analyze({
        ...realRow(),
        'hint1_title_tr': 'T1',
        'hint1_body_tr': 'B1',
        'hint1_title_en': 'E1',
        'hint1_body_en': 'F1',
        'hint3_title_tr': 'T3',
        'hint3_body_tr': 'B3',
        'hint3_title_en': 'E3',
        'hint3_body_en': 'F3',
      });
      expect(d.values.hints[0].isFilled, isTrue);
      expect(d.values.hints[1].isEmpty, isTrue);
      expect(d.values.hints[2].isFilled, isTrue);
      // A gap between cards is the form's own "hintGap" error.
      expect(hasForm(d.errors, ImageFormIssue.hintGap), isTrue);
      final ok = analyze({
        ...realRow(),
        'hint1_title_tr': 'T1',
        'hint1_body_tr': 'B1',
        'hint1_title_en': 'E1',
        'hint1_body_en': 'F1',
      });
      expect(ok.errors, isEmpty);
      expect(ok.plan.fields.values['hints'], isA<List<Object?>>());
    });

    test('a half-filled hint card is an error', () {
      final d = analyze({...realRow(), 'hint1_title_tr': 'only a title'});
      expect(hasForm(d.errors, ImageFormIssue.hintIncomplete), isTrue);
    });

    test('tags: "|" separated, slugified, de-duplicated', () {
      final d = analyze({
        ...realRow(),
        'theme_tags': 'Savaş Sonrası | İstanbul|istanbul||köprü',
      });
      expect(d.values.tags, ['savas_sonrasi', 'istanbul', 'kopru']);
      expect(d.errors, isEmpty);
      final bad = analyze({...realRow(), 'theme_tags': 'ok_tag|?'});
      expect(hasKind(bad.errors, BulkIssueKind.invalidTag), isTrue);
      final many = analyze({
        ...realRow(),
        'theme_tags': List.generate(11, (i) => 'tag$i').join('|'),
      });
      expect(hasForm(many.errors, ImageFormIssue.tagsTooMany), isTrue);
    });

    test('years are typed the form\'s way: whole numbers, minus or U+2212', () {
      final d = analyze({...realRow(), 'year_min': '−499', 'year_max': '-450'});
      expect(d.errors, isEmpty);
      expect(d.plan.fields.values['year_min'], -499);
      expect(d.plan.fields.values['year_max'], -450);
      for (final bad in ['1923.0', 'MÖ 500', '19x', '1e3']) {
        expect(
          hasForm(
            analyze({...realRow(), 'year_min': bad}).errors,
            ImageFormIssue.yearNotNumber,
          ),
          isTrue,
          reason: bad,
        );
      }
      expect(
        hasForm(
          analyze({...realRow(), 'year_min': '2200'}).errors,
          ImageFormIssue.yearRange,
        ),
        isTrue,
      );
      expect(
        hasForm(
          analyze({...realRow(), 'year_min': '1950', 'year_max': '1900'})
              .errors,
          ImageFormIssue.yearOrder,
        ),
        isTrue,
      );
    });

    test('decimals take a dot or a comma', () {
      final d = analyze({...realRow(), 'lat': '41,0136', 'lng': '28.97'});
      expect(d.errors, isEmpty);
      expect(d.plan.fields.values['lat'], 41.0136);
    });
  });

  group('same rules as the form (parity)', () {
    ImageFormValues formValuesOf(BulkDraft d) => d.values;

    test('a complete row sends exactly what the form would send', () {
      final d = analyze({
        ...realRow(),
        'source_name': 'Archive',
        'story_tr': 'Hikaye',
        'theme_tags': 'a_b|c_d',
      });
      expect(d.errors, isEmpty);
      expect(d.warnings, isEmpty);
      final fromForm = planCreate(formValuesOf(d));
      expect(d.plan.fields.values, fromForm.fields.values);
      expect(
        d.plan.fields.values.keys,
        containsAll([
          'kind',
          'era_id',
          'region_id',
          'country_code',
          'internal_title',
          'year_min',
          'lat',
          'license',
          'source_url',
          'theme_tags',
          'story_tr',
          'source_name',
        ]),
      );
      // Real photo: no AI keys.
      expect(d.plan.fields.values.containsKey('ai_model'), isFalse);
      expect(d.plan.fields.values.containsKey('ai_check_clothing'), isFalse);
    });

    test('an AI row sends the AI keys and checks, no source keys', () {
      final d = analyze(aiRow());
      expect(d.errors, isEmpty);
      final f = d.plan.fields.values;
      expect(f['kind'], 'ai');
      expect(f['ai_model'], 'model-x');
      expect(f['ai_generated_on'], '2026-01-02');
      expect(f['ai_check_clothing'], true);
      expect(f['ai_check_architecture'], true);
      expect(f['ai_check_objects_text'], true);
      expect(f.containsKey('source_url'), isFalse);
      expect(f.containsKey('license'), isFalse);
    });

    test('the bulk row and the form agree on every field problem', () {
      final cases = <Map<String, String>>[
        {...realRow(), 'internal_title': ''},
        {...realRow(), 'internal_title': 'x' * 201},
        {...realRow(), 'country_code': 'XXX'},
        {...realRow(), 'source_url': 'ftp://x'},
        {...realRow(), 'lat': '95'},
        {...realRow(), 'lng': '-200'},
        {...realRow(), 'acceptance_radius_km': '0'},
        {...realRow(), 'acceptance_radius_km': '5001'},
        {...realRow(), 'license': 'CC BY-NC 4.0'},
        {...realRow(), 'story_en': 'only english'},
        {...realRow(), 'story_source_url': 'not a url'},
        {...aiRow(), 'ai_generated_on': '2026-13-45'},
        {...aiRow(), 'ai_generated_on': '1999-01-01'},
      ];
      for (final cells in cases) {
        final d = analyze(cells);
        final form = checkImageForm(d.values);
        final fromRow = {
          for (final i in d.errors)
            if (i.form != null) i.form,
        };
        expect(fromRow, form.values.toSet(), reason: '$cells');
        expect(form, isNotEmpty, reason: '$cells');
      }
    });

    test('license outside the whitelist is an error, like on the server', () {
      final d = analyze({...realRow(), 'license': 'CC BY-ND 4.0'});
      expect(hasForm(d.errors, ImageFormIssue.licenseNotAllowed), isTrue);
      expect(d.errors.first.column, 'license');
    });
  });

  group('incomplete answers', () {
    test('a row with only the draft fields is a warning, not an error', () {
      final d = analyze({
        'file': 'a.jpg',
        'internal_title': 'Only a draft',
        'kind': 'real',
        'era': 'modern',
        'region': 'europe',
        'country_code': 'DE',
      });
      expect(d.errors, isEmpty);
      expect(hasKind(d.warnings, BulkIssueKind.answerIncomplete), isTrue);
      final w = d.warnings.firstWhere(
        (i) => i.kind == BulkIssueKind.answerIncomplete,
      );
      expect(w.detail, contains('year_min'));
      expect(w.detail, contains('license'));
      // Only the five draft fields go along (no answer keys).
      expect(d.plan.fields.values.keys.toSet(), {
        'kind',
        'era_id',
        'region_id',
        'country_code',
        'internal_title',
      });
      expect(d.plan.answerComplete, isFalse);
      expect(d.plan.draftOk, isTrue);
    });

    test('missing draft fields are errors', () {
      final d = analyze({'file': 'a.jpg', 'kind': 'real'});
      expect(hasForm(d.errors, ImageFormIssue.titleRequired), isTrue);
      expect(hasForm(d.errors, ImageFormIssue.eraRequired), isTrue);
      expect(hasForm(d.errors, ImageFormIssue.regionRequired), isTrue);
      expect(hasForm(d.errors, ImageFormIssue.countryFormat), isTrue);
    });

    test('an empty file cell is an error', () {
      final d = analyze({...realRow(), 'file': ' '});
      expect(hasKind(d.errors, BulkIssueKind.fileMissingCell), isTrue);
    });

    test(
      'AI and source fields on the wrong kind are ignored with a warning',
      () {
        final real = analyze({...realRow(), 'ai_model': 'm'});
        expect(hasKind(real.warnings, BulkIssueKind.ignoredAiFields), isTrue);
        expect(real.plan.fields.values.containsKey('ai_model'), isFalse);
        final ai = analyze({...aiRow(), 'author': 'someone'});
        expect(hasKind(ai.warnings, BulkIssueKind.ignoredSourceFields), isTrue);
        expect(ai.plan.fields.values.containsKey('author'), isFalse);
      },
    );
  });
}
