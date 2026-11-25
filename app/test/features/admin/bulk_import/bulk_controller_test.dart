import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/csv/csv_parser.dart';
import 'package:histoguessr/core/upload/upload_error.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_controller.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_models.dart';
import 'package:histoguessr/features/admin/image_form/image_form_state.dart';

import '../../../helpers/fake_game_api.dart';
import 'bulk_test_data.dart';
import 'bulk_test_env.dart';

/// Loads [rows] as the CSV and [files] as the images, then waits for the
/// pool scan and the size reads.
Future<(BulkHarness, dynamic, BulkImportController)> load(
  List<Map<String, String>> rows,
  List<FakeFile> files, {
  void Function(BulkHarness h)? tune,
}) async {
  final h = BulkHarness();
  tune?.call(h);
  final c = h.container();
  addTearDown(c.dispose);
  final n = c.read(bulkImportControllerProvider.notifier);
  await n.scanPool();
  h.setCsv(csvOf(rows));
  await n.pickCsv();
  h.setImages(files);
  await n.pickImages();
  return (h, c, n);
}

BulkState stateOf(dynamic c) =>
    c.read(bulkImportControllerProvider) as BulkState;

BulkRow row(BulkState s, int number) =>
    s.rows.firstWhere((r) => r.number == number);

void main() {
  group('preview', () {
    test(
      'rows get a status from the file, the size and the form rules',
      () async {
        final (h, c, _) = await load(
          [
            realRow(file: 'ok.jpg', title: 'One'),
            realRow(file: 'missing.jpg', title: 'Two'),
            realRow(file: 'small.jpg', title: 'Three'),
            realRow(file: 'medium.jpg', title: 'Four'),
            {...realRow(file: 'wide.jpg', title: 'Five'), 'license': ''},
          ],
          [
            FakeFile('OK.JPG'),
            FakeFile('small.jpg', w: 800, h: 600),
            FakeFile('medium.jpg', w: 1200, h: 800),
            FakeFile('wide.jpg', w: 2000, h: 500),
            FakeFile('extra.jpg'),
          ],
        );
        final s = stateOf(c);
        expect(s.phase, BulkPhase.preview);
        expect(s.measuring, isFalse);
        // File names match without regard to case.
        expect(row(s, 1).status, BulkRowStatus.ready);
        expect(row(s, 1).size?.width, 1600);
        expect(
          row(s, 2).errors.any((i) => i.kind == BulkIssueKind.fileNotFound),
          isTrue,
        );
        expect(
          row(s, 3).errors.any((i) => i.kind == BulkIssueKind.tooSmall),
          isTrue,
        );
        // 1000-1599: a warning only.
        expect(row(s, 4).status, BulkRowStatus.warning);
        expect(
          row(
            s,
            4,
          ).warnings.any((i) => i.kind == BulkIssueKind.belowPublishSize),
          isTrue,
        );
        // Cropped in the game frame + answer incomplete (no licence).
        final w = row(s, 5).warnings.map((i) => i.kind).toSet();
        expect(
          w,
          containsAll([BulkIssueKind.ratio, BulkIssueKind.answerIncomplete]),
        );
        expect(row(s, 5).errors, isEmpty);
        expect(s.unusedFiles, ['extra.jpg']);
        expect(h.upload.calls, 0);
        expect(h.api.adminCreates, isEmpty);
      },
    );

    test('sizes are read from the file heads, never the whole file', () async {
      final f = FakeFile('a.jpg', w: 3000, h: 2000, orientation: 6);
      final (_, c, _) = await load([realRow(file: 'a.jpg')], [f]);
      expect(f.fullReads, 0);
      expect(f.prefixReads, greaterThan(0));
      // EXIF orientation 6: the game shows it turned.
      expect(row(stateOf(c), 1).size?.width, 2000);
      expect(row(stateOf(c), 1).size?.height, 3000);
    });

    test(
      'a file that is too large for the browser pipeline is an error',
      () async {
        final (_, c, _) = await load(
          [realRow(file: 'big.jpg')],
          [FakeFile('big.jpg', size: 51 * 1024 * 1024)],
        );
        expect(
          row(
            stateOf(c),
            1,
          ).errors.any((i) => i.kind == BulkIssueKind.sourceTooLarge),
          isTrue,
        );
      },
    );

    test('the same file in two rows, and two files with one name', () async {
      final (_, c, _) = await load(
        [
          realRow(file: 'a.jpg', title: 'One'),
          realRow(file: 'A.jpg', title: 'Two'),
          realRow(file: 'dup.jpg', title: 'Three'),
        ],
        [FakeFile('a.jpg'), FakeFile('dup.jpg'), FakeFile('DUP.jpg')],
      );
      final s = stateOf(c);
      expect(row(s, 1).errors, isEmpty);
      expect(
        row(s, 2).errors.any((i) => i.kind == BulkIssueKind.fileDuplicateInCsv),
        isTrue,
      );
      expect(
        row(s, 3).errors.any((i) => i.kind == BulkIssueKind.fileAmbiguous),
        isTrue,
      );
    });

    test('duplicate titles and links: in the CSV and in the pool', () async {
      final (_, c, _) = await load(
        [
          {
            ...realRow(file: 'a.jpg', title: 'Same'),
            'source_url': 'https://x.test/1',
          },
          {
            ...realRow(file: 'b.jpg', title: 'same '),
            'source_url': 'https://x.test/1',
          },
          {
            ...realRow(file: 'c.jpg', title: 'görsel 1'),
            'source_url': 'https://example.org/a',
          },
          {
            ...realRow(file: 'd.jpg', title: 'Fresh'),
            'source_url': 'https://fresh.test/',
          },
        ].map((r) => {...r, 'source_url': r['source_url']!}).toList(),
        [
          for (final n in ['a', 'b', 'c', 'd']) FakeFile('$n.jpg'),
        ],
        tune: (h) =>
            h.api.adminPageBuilder = (limit, offset) =>
                makeAdminPage(limit: limit, offset: offset),
      );
      final s = stateOf(c);
      Set<BulkIssueKind?> kinds(int n) =>
          row(s, n).warnings.map((i) => i.kind).toSet();
      expect(kinds(1), isNot(contains(BulkIssueKind.csvDuplicateTitle)));
      expect(
        kinds(2),
        containsAll([
          BulkIssueKind.csvDuplicateTitle,
          BulkIssueKind.csvDuplicateUrl,
        ]),
      );
      expect(
        kinds(3),
        containsAll([
          BulkIssueKind.poolDuplicateTitle,
          BulkIssueKind.poolDuplicateUrl,
        ]),
      );
      expect(kinds(4), isEmpty);
      // Duplicates warn, they never block.
      expect(row(s, 2).errors, isEmpty);
      expect(row(s, 3).selectable, isTrue);
      expect(s.poolScan, PoolScan.done);
    });

    test(
      'the pool scan reads 200 at a time and notes a partial scan',
      () async {
        final (h, c, _) = await load(
          [realRow(file: 'a.jpg')],
          [FakeFile('a.jpg')],
          tune: (h) => h.api.adminPageBuilder = (limit, offset) =>
              makeAdminPage(
                total: 9999,
                limit: limit,
                offset: offset,
                count: 1,
              ),
        );
        expect(h.api.adminImageRequests.first.limit, 200);
        expect(h.api.adminImageRequests.length, poolScanMaxPages);
        expect(stateOf(c).poolScan, PoolScan.partial);
      },
    );

    test('a failed pool scan only switches the duplicate check off', () async {
      final (_, c, _) = await load(
        [realRow(file: 'a.jpg')],
        [FakeFile('a.jpg')],
        tune: (h) => h.api.adminImagesError = const NetworkError(),
      );
      final s = stateOf(c);
      expect(s.poolScan, PoolScan.failed);
      expect(row(s, 1).status, BulkRowStatus.ready);
    });

    test('more than 100 images are refused', () async {
      final (_, c, _) = await load(
        [realRow(file: 'a.jpg')],
        [for (var i = 0; i < 101; i++) FakeFile('f$i.jpg')],
      );
      final s = stateOf(c);
      expect(s.fileProblems, contains(BulkFileProblem.tooManyFiles));
      expect(s.files, isEmpty);
    });

    test('exactly 100 images are fine', () async {
      final (_, c, _) = await load(
        [realRow(file: 'f0.jpg')],
        [for (var i = 0; i < 100; i++) FakeFile('f$i.jpg')],
      );
      expect(stateOf(c).fileProblems, isEmpty);
      expect(stateOf(c).files, hasLength(100));
    });

    test('a CSV that is not UTF-8 is reported', () async {
      final h = BulkHarness();
      final c = h.container();
      addTearDown(c.dispose);
      h.csvChoice = [
        bytesHandle('x.csv', [0xFF, 0xFE, 0xFA, 0x80]),
      ];
      await c.read(bulkImportControllerProvider.notifier).pickCsv();
      expect(stateOf(c).fileProblems, [BulkFileProblem.notUtf8]);
    });

    test('era / region lists that cannot be read stop the analysis', () async {
      final h = BulkHarness()..api.optionsError = const NetworkError();
      final c = h.container();
      addTearDown(c.dispose);
      h.setCsv(csvOf([realRow()]));
      await c.read(bulkImportControllerProvider.notifier).pickCsv();
      expect(stateOf(c).loadFailed, isTrue);
      expect(stateOf(c).rows, isEmpty);
    });
  });

  group('selection', () {
    test('only rows without errors can be selected', () async {
      final (_, c, n) = await load(
        [
          realRow(file: 'a.jpg', title: 'A'),
          realRow(file: 'nope.jpg', title: 'B'),
        ],
        [FakeFile('a.jpg')],
      );
      n.toggle(2);
      expect(row(stateOf(c), 2).selected, isFalse);
      n.toggle(1);
      expect(row(stateOf(c), 1).selected, isTrue);
      n.toggle(1);
      expect(row(stateOf(c), 1).selected, isFalse);
      n.toggleAll();
      expect(stateOf(c).selected.map((r) => r.number), [1]);
      n.toggleAll();
      expect(stateOf(c).selected, isEmpty);
    });

    test('nothing selected = nothing starts', () async {
      final (h, c, n) = await load(
        [realRow(file: 'a.jpg')],
        [FakeFile('a.jpg')],
      );
      expect(stateOf(c).canStart, isFalse);
      await n.start();
      expect(h.upload.calls, 0);
      expect(stateOf(c).phase, BulkPhase.preview);
    });
  });

  group('import', () {
    final rows = [
      realRow(file: 'a.jpg', title: 'A'),
      aiRow(file: 'b.png', title: 'B'),
      {
        'file': 'c.jpg',
        'internal_title': 'C',
        'kind': 'real',
        'era': 'modern',
        'region': 'europe',
        'country_code': 'DE',
      },
    ];
    List<FakeFile> files() => [
      FakeFile('a.jpg'),
      FakeFile('b.png'),
      FakeFile('c.jpg'),
    ];

    test(
      'rows go one after another: upload, then create, in CSV order',
      () async {
        final fs = files();
        final (h, c, n) = await load(rows, fs);
        n.toggleAll();
        await n.start();
        final s = stateOf(c);
        expect(h.upload.calls, 3);
        expect(h.upload.maxInFlight, 1);
        expect(h.api.adminCreates.map((e) => e.fields['internal_title']), [
          'A',
          'B',
          'C',
        ]);
        expect(h.api.adminCreates.map((e) => e.uploadId), [
          '00000000-0000-4000-8000-000000000001',
          '00000000-0000-4000-8000-000000000002',
          '00000000-0000-4000-8000-000000000003',
        ]);
        expect(s.phase, BulkPhase.finished);
        expect(s.doneCount, 3);
        expect(s.rows.every((r) => r.run == BulkRun.done), isTrue);
        expect(s.rows.every((r) => r.imageId != null), isTrue);
        expect(s.runTotal, 3);
        expect(s.runProcessed, 3);
        // Each file was read once, in full, only when its turn came.
        expect([for (final f in fs) f.fullReads], [1, 1, 1]);
        // The third row only sends its draft fields.
        expect(h.api.adminCreates[2].fields.keys.toSet(), {
          'kind',
          'era_id',
          'region_id',
          'country_code',
          'internal_title',
        });
        expect(h.api.adminCreates[1].fields['ai_check_clothing'], true);
      },
    );

    test('the sent fields are what the form would send', () async {
      final (h, _, n) = await load([rows.first], [FakeFile('a.jpg')]);
      n.toggleAll();
      await n.start();
      final f = h.api.adminCreates.single.fields;
      expect(f['era_id'], 'nineteenth_century');
      expect(f['region_id'], 'turkey');
      expect(f['year_min'], 1903);
      expect(f['license'], 'CC BY 4.0');
      expect(f.containsKey('status'), isFalse);
    });

    test('a failing row does not stop the others', () async {
      final (h, c, n) = await load(rows, files());
      h.upload.script.addAll([const ImageUploadError('too_small')]);
      n.toggleAll();
      await n.start();
      final s = stateOf(c);
      expect(row(s, 1).run, BulkRun.failed);
      expect(row(s, 1).failure?.stage, BulkFailureStage.upload);
      expect(row(s, 1).failure?.code, 'too_small');
      expect(row(s, 1).orphan, isFalse);
      expect(row(s, 2).run, BulkRun.done);
      expect(row(s, 3).run, BulkRun.done);
      expect(h.api.adminCreates, hasLength(2));
      expect(s.phase, BulkPhase.finished);
      expect(s.stopCode, isNull);
    });

    test(
      'an upload that succeeded but a create that failed is an orphan',
      () async {
        final (h, c, n) = await load([rows.first], [FakeFile('a.jpg')]);
        h.api.adminWriteError = const AdminImageError(
          'duplicate_image',
          '55000',
        );
        n.toggleAll();
        await n.start();
        final r = row(stateOf(c), 1);
        expect(h.upload.calls, 1);
        expect(r.run, BulkRun.failed);
        expect(r.orphan, isTrue);
        expect(r.failure?.stage, BulkFailureStage.create);
        expect(r.failure?.code, 'duplicate_image');
        expect(r.imageId, isNull);
      },
    );

    test('too many uploads stops the queue, the rest stay for later', () async {
      final (h, c, n) = await load(rows, files());
      h.upload.script.addAll([const ImageUploadError('too_many_uploads')]);
      n.toggleAll();
      await n.start();
      var s = stateOf(c);
      expect(h.upload.calls, 1);
      expect(s.stopCode, 'too_many_uploads');
      expect(s.phase, BulkPhase.finished);
      expect(row(s, 1).run, BulkRun.failed);
      expect(row(s, 2).run, BulkRun.pending);
      expect(row(s, 3).run, BulkRun.pending);
      expect(row(s, 2).selected, isTrue);

      // Later, the same selection goes on (failed rows are tried again).
      h.upload.script.clear();
      await n.start();
      s = stateOf(c);
      expect(s.stopCode, isNull);
      expect(s.rows.every((r) => r.run == BulkRun.done), isTrue);
      expect(h.api.adminCreates, hasLength(3));
    });

    test('a lost admin session stops the queue too', () async {
      final (h, c, n) = await load(rows, files());
      h.api.adminWriteError = const MfaRequired();
      n.toggleAll();
      await n.start();
      final s = stateOf(c);
      expect(h.upload.calls, 1);
      expect(s.stopCode, 'mfa_required');
      expect(row(s, 1).orphan, isTrue);
    });

    test(
      'cancel stops before the next row, the running one finishes',
      () async {
        final (h, c, n) = await load(rows, files());
        h.upload.onCall = (call) {
          if (call == 1) n.cancel();
        };
        n.toggleAll();
        await n.start();
        final s = stateOf(c);
        expect(row(s, 1).run, BulkRun.done);
        expect(row(s, 2).run, BulkRun.pending);
        expect(row(s, 3).run, BulkRun.pending);
        expect(h.upload.calls, 1);
        expect(s.phase, BulkPhase.finished);
        expect(s.cancelRequested, isFalse);
        expect(s.stopCode, isNull);
      },
    );

    test('a second start while running does nothing (no double add)', () async {
      final (h, c, n) = await load(rows, files());
      n.toggleAll();
      final first = n.start();
      final second = n.start();
      await Future.wait([first, second]);
      expect(h.upload.calls, 3);
      expect(h.api.adminCreates, hasLength(3));
      expect(stateOf(c).doneCount, 3);
    });

    test('rows added once are never added again', () async {
      final (h, c, n) = await load(rows, files());
      n.toggleAll();
      await n.start();
      expect(stateOf(c).selectable, isEmpty);
      n.toggleAll();
      await n.start();
      expect(h.upload.calls, 3);
    });

    test(
      'an added row puts its title and link in the pool for the rest',
      () async {
        final (_, c, n) = await load(
          [
            realRow(file: 'a.jpg', title: 'Same'),
            realRow(file: 'b.jpg', title: 'Other'),
          ],
          [FakeFile('a.jpg'), FakeFile('b.jpg')],
        );
        n.toggle(1);
        await n.start();
        final s = stateOf(c);
        // Row 2 shares the link of the row that was just added.
        expect(
          row(
            s,
            2,
          ).warnings.any((i) => i.kind == BulkIssueKind.poolDuplicateUrl),
          isTrue,
        );
      },
    );

    test('rows with errors are never sent', () async {
      final (h, _, n) = await load(
        [realRow(file: 'a.jpg'), realRow(file: 'gone.jpg', title: 'G')],
        [FakeFile('a.jpg')],
      );
      n.toggleAll();
      await n.start();
      expect(h.upload.calls, 1);
    });
  });

  group('report', () {
    test('a report without answer values', () async {
      final (h, _, n) = await load(
        [
          realRow(file: 'a.jpg', title: 'Secret Title A'),
          {
            ...realRow(file: 'b.jpg', title: 'B'),
            'source_url': 'https://other.test/x',
          },
          realRow(file: 'missing.jpg', title: 'C'),
        ],
        [FakeFile('a.jpg'), FakeFile('b.jpg')],
      );
      n.toggle(1);
      n.toggle(2);
      await n.start();
      await n.downloadReport();
      final file = h.share.files.last;
      expect(file.name, startsWith('histoguessr-toplu-rapor-'));
      expect(file.mime, 'text/csv');
      expect(file.bytes.take(3), [0xEF, 0xBB, 0xBF]);
      final text = utf8Decode(file.bytes);
      final records = parseCsv(text);
      expect(records.first, [
        'row',
        'file',
        'status',
        'image_id',
        'error_code',
        'note',
      ]);
      expect(records[1].sublist(0, 3), ['1', 'a.jpg', 'added']);
      expect(records[1][3], isNotEmpty);
      expect(records[3].sublist(0, 3), ['3', 'missing.jpg', 'not_run']);
      expect(records[3][4], 'validation');
      // Answer values, titles and links never reach the report.
      for (final secret in [
        'Secret Title A',
        'example.org',
        'other.test',
        'Galata',
        'CC BY',
        '41.02',
      ]) {
        expect(text, isNot(contains(secret)));
      }
    });

    test('failed, orphan and skipped rows are named', () async {
      final (h, _, n) = await load(
        [
          realRow(file: 'a.jpg', title: 'A'),
          {
            ...realRow(file: 'b.jpg', title: 'B'),
            'source_url': 'https://b.test/',
          },
          {
            ...realRow(file: 'c.jpg', title: 'C'),
            'source_url': 'https://c.test/',
          },
        ],
        [FakeFile('a.jpg'), FakeFile('b.jpg'), FakeFile('c.jpg')],
      );
      h.upload.script.add(const ImageUploadError('thumb_mismatch'));
      n.toggle(1);
      n.toggle(2);
      h.api.adminWriteError = const AdminImageError('invalid_license', '22023');
      await n.start();
      await n.downloadReport();
      final records = parseCsv(utf8Decode(h.share.files.last.bytes));
      expect(records[1], ['1', 'a.jpg', 'failed', '', 'thumb_mismatch', '']);
      expect(records[2], [
        '2',
        'b.jpg',
        'failed',
        '',
        'invalid_license',
        'orphan_upload',
      ]);
      expect(records[3], ['3', 'c.jpg', 'skipped', '', '', '']);
    });

    test('the report says why a stopped run did not finish', () async {
      final (h, _, n) = await load(
        [
          realRow(file: 'a.jpg', title: 'A'),
          {
            ...realRow(file: 'b.jpg', title: 'B'),
            'source_url': 'https://b.test/',
          },
        ],
        [FakeFile('a.jpg'), FakeFile('b.jpg')],
      );
      h.upload.script.add(const ImageUploadError('too_many_uploads'));
      n.toggleAll();
      await n.start();
      await n.downloadReport();
      final records = parseCsv(utf8Decode(h.share.files.last.bytes));
      expect(records[1][2], 'failed');
      expect(records[2].sublist(2), ['not_run', '', 'too_many_uploads', '']);
    });

    test(
      'the template download is a CSV with the header and one example',
      () async {
        final h = BulkHarness();
        final c = h.container();
        addTearDown(c.dispose);
        await c.read(bulkImportControllerProvider.notifier).downloadTemplate();
        final f = h.share.files.single;
        expect(f.name, 'histoguessr-toplu-sablon.csv');
        final records = parseCsv(utf8Decode(f.bytes));
        expect(records, hasLength(2));
        expect(records.first, contains('internal_title'));
      },
    );
  });

  test('the form issue type covers the licence rule (sanity)', () {
    expect(ImageFormIssue.values, contains(ImageFormIssue.licenseNotAllowed));
  });
}
