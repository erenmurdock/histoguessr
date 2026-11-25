import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/game_error.dart';
import '../../../core/providers.dart';
import '../../../core/csv/csv_writer.dart';
import '../../../core/upload/image_dimensions.dart';
import '../../../core/upload/upload_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/play_setup_l10n.dart';
import '../../game_over/game_over_providers.dart';
import '../../play_setup/play_setup_controller.dart';
import 'bulk_columns.dart';
import 'bulk_evaluate.dart';
import 'bulk_models.dart';
import 'bulk_report.dart';
import 'bulk_row_mapper.dart';

enum BulkPhase { empty, preview, running, finished }

/// The scan of the existing pool for duplicate titles and links.
enum PoolScan { idle, loading, done, partial, failed }

/// Pages of 200 read at most (5000 images).
const int poolScanMaxPages = 25;
const int _poolPageSize = 200;

/// Bytes read from a file start to find its pixel size; JPEGs with a big
/// EXIF block get one longer second read.
const int _headBytes = 256 * 1024;
const int _headBytesLong = 2 * 1024 * 1024;

/// Errors that make going on pointless: the queue stops.
const Set<String> _stopCodes = {
  'too_many_uploads',
  'admin_required',
  'mfa_required',
  'not_authenticated',
};

/// Everything the bulk import screen shows (A8.4). Rows hold secret answer
/// values: never logged or printed.
class BulkState {
  const BulkState({
    this.phase = BulkPhase.empty,
    this.csvName,
    this.fileProblems = const [],
    this.unknownColumns = const [],
    this.rows = const [],
    this.files = const [],
    this.pool = const PoolIndex(),
    this.poolScan = PoolScan.idle,
    this.poolTotal = 0,
    this.measuring = false,
    this.stopCode,
    this.cancelRequested = false,
    this.runTotal = 0,
    this.runProcessed = 0,
    this.loadFailed = false,
    this.shareFailed = false,
  });

  final BulkPhase phase;
  final String? csvName;
  final List<BulkFileProblem> fileProblems;
  final List<String> unknownColumns;
  final List<BulkRow> rows;
  final List<BulkFileInfo> files;
  final PoolIndex pool;
  final PoolScan poolScan;
  final int poolTotal;
  final bool measuring;

  /// Why the last run stopped before the end (an error code), if it did.
  final String? stopCode;
  final bool cancelRequested;

  /// Rows of the current run and how many of them are done (added or failed).
  final int runTotal;
  final int runProcessed;

  /// Era / region names could not be read (the CSV was not analysed).
  final bool loadFailed;
  final bool shareFailed;

  bool get running => phase == BulkPhase.running;

  List<BulkRow> get selectable => [
    for (final r in rows)
      if (r.selectable) r,
  ];
  List<BulkRow> get selected => [
    for (final r in rows)
      if (r.selected && r.selectable) r,
  ];

  int get doneCount => rows.where((r) => r.run == BulkRun.done).length;
  int get failedCount => rows.where((r) => r.run == BulkRun.failed).length;

  List<String> get unusedFiles => unusedFileNames(files, rows);

  bool get canStart =>
      !running && !measuring && selected.isNotEmpty && phase != BulkPhase.empty;

  BulkState copyWith({
    BulkPhase? phase,
    String? csvName,
    List<BulkFileProblem>? fileProblems,
    List<String>? unknownColumns,
    List<BulkRow>? rows,
    List<BulkFileInfo>? files,
    PoolIndex? pool,
    PoolScan? poolScan,
    int? poolTotal,
    bool? measuring,
    String? stopCode,
    bool clearStop = false,
    bool? cancelRequested,
    int? runTotal,
    int? runProcessed,
    bool? loadFailed,
    bool? shareFailed,
  }) => BulkState(
    phase: phase ?? this.phase,
    csvName: csvName ?? this.csvName,
    fileProblems: fileProblems ?? this.fileProblems,
    unknownColumns: unknownColumns ?? this.unknownColumns,
    rows: rows ?? this.rows,
    files: files ?? this.files,
    pool: pool ?? this.pool,
    poolScan: poolScan ?? this.poolScan,
    poolTotal: poolTotal ?? this.poolTotal,
    measuring: measuring ?? this.measuring,
    stopCode: clearStop ? null : (stopCode ?? this.stopCode),
    cancelRequested: cancelRequested ?? this.cancelRequested,
    runTotal: runTotal ?? this.runTotal,
    runProcessed: runProcessed ?? this.runProcessed,
    loadFailed: loadFailed ?? this.loadFailed,
    shareFailed: shareFailed ?? this.shareFailed,
  );
}

final bulkImportControllerProvider =
    NotifierProvider.autoDispose<BulkImportController, BulkState>(
      BulkImportController.new,
    );

class BulkImportController extends Notifier<BulkState> {
  bool _cancel = false;
  int _epoch = 0;
  Set<int> _targets = const {};

  @override
  BulkState build() => const BulkState();

  // --- pool scan -------------------------------------------------------

  /// Reads the pool once for duplicate titles and links (no new RPC: the
  /// admin list carries both). A failure only switches the check off.
  Future<void> scanPool() async {
    if (state.poolScan == PoolScan.loading || state.poolScan == PoolScan.done) {
      return;
    }
    state = state.copyWith(poolScan: PoolScan.loading);
    final titles = <String>{};
    final urls = <String>{};
    var total = 0;
    var partial = false;
    try {
      final api = ref.read(gameApiProvider);
      for (var page = 0; page < poolScanMaxPages; page++) {
        final p = await api.adminListImages(
          limit: _poolPageSize,
          offset: page * _poolPageSize,
        );
        if (!ref.mounted) return;
        total = p.total;
        for (final i in p.items) {
          titles.add(foldTitle(i.internalTitle));
          final url = i.answer?.sourceUrl;
          if (url != null && url.trim().isNotEmpty) urls.add(foldUrl(url));
        }
        if (!p.hasNext) break;
        if (page == poolScanMaxPages - 1) partial = true;
      }
    } on Object {
      if (!ref.mounted) return;
      state = state.copyWith(poolScan: PoolScan.failed);
      return;
    }
    if (!ref.mounted) return;
    state = state.copyWith(
      pool: PoolIndex(
        titles: {...titles, ...state.pool.titles},
        urls: {...urls, ...state.pool.urls},
      ),
      poolScan: partial ? PoolScan.partial : PoolScan.done,
      poolTotal: total,
    );
    _reevaluate();
  }

  // --- choosing the CSV and the images -----------------------------------

  Future<void> pickCsv() async {
    if (state.running) return;
    final picked = await ref.read(csvFilePickerProvider)();
    if (picked.isEmpty || !ref.mounted) return;
    final handle = picked.first;
    String text;
    try {
      final bytes = await handle.readBytes();
      text = utf8.decode(bytes);
    } on FormatException {
      if (!ref.mounted) return;
      state = state.copyWith(
        csvName: handle.name,
        fileProblems: const [BulkFileProblem.notUtf8],
        unknownColumns: const [],
        rows: const [],
        phase: BulkPhase.preview,
        loadFailed: false,
      );
      return;
    } on Object {
      return;
    }
    final BulkLookup lookup;
    try {
      lookup = await _lookup();
    } on Object {
      if (!ref.mounted) return;
      state = state.copyWith(loadFailed: true);
      return;
    }
    if (!ref.mounted) return;
    final csv = readBulkCsv(text, lookup);
    final rows = [
      for (final d in csv.drafts)
        BulkRow(draft: d, errors: d.errors, warnings: d.warnings),
    ];
    state = state.copyWith(
      csvName: handle.name,
      fileProblems: csv.problems,
      unknownColumns: csv.unknownColumns,
      rows: rows,
      phase: BulkPhase.preview,
      loadFailed: false,
      clearStop: true,
    );
    _reevaluate();
  }

  Future<BulkLookup> _lookup() async {
    final options = await ref.read(filterOptionsProvider.future);
    final tr = lookupAppLocalizations(const Locale('tr'));
    final en = lookupAppLocalizations(const Locale('en'));
    return BulkLookup.build(
      eraIds: options.eraIds,
      regionIds: options.regionIds,
      eraNames: [tr.eraName, en.eraName],
      regionNames: [(id) => tr.regionName(id), (id) => en.regionName(id)],
    );
  }

  Future<void> pickImages() async {
    if (state.running) return;
    final picked = await ref.read(imageFilesPickerProvider)();
    if (picked.isEmpty || !ref.mounted) return;
    final problems = [
      for (final p in state.fileProblems)
        if (p != BulkFileProblem.tooManyFiles) p,
    ];
    if (picked.length > bulkMaxItems) {
      state = state.copyWith(
        fileProblems: [...problems, BulkFileProblem.tooManyFiles],
        files: const [],
        phase: state.phase == BulkPhase.empty ? BulkPhase.preview : null,
      );
      _reevaluate();
      return;
    }
    final epoch = ++_epoch;
    final infos = [for (final h in picked) BulkFileInfo(handle: h)];
    state = state.copyWith(
      fileProblems: problems,
      files: infos,
      measuring: true,
      phase: state.phase == BulkPhase.empty ? BulkPhase.preview : null,
    );
    _reevaluate();
    await _measure(infos, epoch);
  }

  /// Reads the pixel sizes from the file heads, four files at a time; a
  /// result for an older file selection is dropped.
  Future<void> _measure(List<BulkFileInfo> infos, int epoch) async {
    var next = 0;
    Future<void> worker() async {
      while (true) {
        if (!ref.mounted || epoch != _epoch) return;
        final i = next++;
        if (i >= infos.length) return;
        final h = infos[i].handle;
        ImageSize? size;
        try {
          var head = await h.readPrefix(_headBytes);
          var probe = probeImageSize(head, complete: h.size <= head.length);
          if (probe.needsMore && h.size > head.length) {
            head = await h.readPrefix(_headBytesLong);
            probe = probeImageSize(head, complete: h.size <= head.length);
          }
          size = probe.size;
        } on Object {
          size = null;
        }
        if (!ref.mounted || epoch != _epoch) return;
        final updated = [
          for (final f in state.files)
            if (identical(f.handle, h))
              f.copyWith(size: size, measured: true)
            else
              f,
        ];
        state = state.copyWith(files: updated);
        _reevaluate();
      }
    }

    await Future.wait([for (var k = 0; k < 4; k++) worker()]);
    if (ref.mounted && epoch == _epoch) {
      state = state.copyWith(measuring: false);
    }
  }

  void _reevaluate() {
    if (!ref.mounted) return;
    state = state.copyWith(
      rows: evaluateRows(
        state.rows,
        files: indexFiles(state.files),
        pool: state.pool,
      ),
    );
  }

  // --- selection -----------------------------------------------------------

  void toggle(int number) {
    if (state.running) return;
    state = state.copyWith(
      rows: [
        for (final r in state.rows)
          if (r.number == number && r.selectable)
            r.copyWith(selected: !r.selected)
          else
            r,
      ],
    );
  }

  /// Selects every row that can be added (or clears the selection when all
  /// of them already are).
  void toggleAll() {
    if (state.running) return;
    final all = state.selectable;
    final allOn = all.isNotEmpty && all.every((r) => r.selected);
    state = state.copyWith(
      rows: [
        for (final r in state.rows)
          if (r.selectable) r.copyWith(selected: !allOn) else r,
      ],
    );
  }

  // --- the import ----------------------------------------------------------

  void cancel() {
    if (!state.running) return;
    _cancel = true;
    state = state.copyWith(cancelRequested: true);
  }

  /// Adds the selected rows ONE AFTER ANOTHER: file -> browser processing ->
  /// upload -> `admin_create_image`. A failed row never stops the others,
  /// except the errors in [_stopCodes]. Cancelling stops before the next row.
  Future<void> start() async {
    if (!state.canStart) return;
    final targets = [for (final r in state.selected) r.number];
    _targets = targets.toSet();
    _cancel = false;
    _setRows(
      (r) => targets.contains(r.number)
          ? r.copyWith(run: BulkRun.pending, clearFailure: true, orphan: false)
          : r,
    );
    state = state.copyWith(
      phase: BulkPhase.running,
      clearStop: true,
      cancelRequested: false,
      runTotal: targets.length,
      runProcessed: 0,
    );
    final api = ref.read(gameApiProvider);
    final uploads = ref.read(imageUploadServiceProvider);
    String? stop;

    for (final number in targets) {
      if (_cancel || !ref.mounted) break;
      final row = state.rows.firstWhere((r) => r.number == number);
      final handle = row.file;
      if (handle == null) continue;
      _patch(number, (r) => r.copyWith(run: BulkRun.running));

      String uploadId;
      try {
        // One file's bytes at a time; dropped when this block ends.
        final Uint8List bytes = await handle.readBytes();
        final uploaded = await uploads.upload(bytes);
        uploadId = uploaded.uploadId;
      } on ImageUploadError catch (e) {
        if (!ref.mounted) return;
        _patch(
          number,
          (r) => r.copyWith(
            run: BulkRun.failed,
            failure: BulkFailure(BulkFailureStage.upload, e.code),
          ),
        );
        if (_stopCodes.contains(e.code)) {
          stop = e.code;
          break;
        }
        continue;
      } on Object catch (e) {
        if (!ref.mounted) return;
        _patch(
          number,
          (r) => r.copyWith(
            run: BulkRun.failed,
            failure: BulkFailure(
              BulkFailureStage.other,
              'unknown',
              error: GameError.fromException(e),
            ),
          ),
        );
        continue;
      }
      if (!ref.mounted) return;

      try {
        final detail = await api.adminCreateImage(
          uploadId: uploadId,
          fields: row.draft.plan.fields,
        );
        if (!ref.mounted) return;
        _patch(
          number,
          (r) => r.copyWith(
            run: BulkRun.done,
            imageId: detail.id,
            selected: false,
            clearFailure: true,
          ),
        );
        state = state.copyWith(
          pool: state.pool.withAdded(
            row.draft.values.title,
            row.draft.values.kind == 'real' ? row.draft.values.sourceUrl : null,
          ),
        );
        _reevaluate();
      } on Object catch (e) {
        if (!ref.mounted) return;
        final err = GameError.fromException(e);
        final code = err is AdminImageError ? err.code : _codeOf(err);
        _patch(
          number,
          (r) => r.copyWith(
            run: BulkRun.failed,
            orphan: true,
            failure: BulkFailure(
              err is AdminImageError
                  ? BulkFailureStage.create
                  : BulkFailureStage.other,
              code,
              error: err is AdminImageError ? null : err,
            ),
          ),
        );
        if (_stopCodes.contains(code)) {
          stop = code;
          break;
        }
      }
    }

    if (!ref.mounted) return;
    // Rows that never ran go back to "pending" so the next run picks them up.
    _setRows(
      (r) => r.run == BulkRun.running ? r.copyWith(run: BulkRun.pending) : r,
    );
    state = state.copyWith(
      phase: BulkPhase.finished,
      stopCode: stop,
      cancelRequested: false,
    );
    _cancel = false;
  }

  String _codeOf(GameError e) => switch (e) {
    NotAuthenticated() => 'not_authenticated',
    AdminRequired() => 'admin_required',
    MfaRequired() => 'mfa_required',
    _ => 'unknown',
  };

  void _setRows(BulkRow Function(BulkRow) f) {
    state = state.copyWith(rows: [for (final r in state.rows) f(r)]);
  }

  void _patch(int number, BulkRow Function(BulkRow) f) {
    _setRows((r) => r.number == number ? f(r) : r);
    state = state.copyWith(
      runProcessed: state.rows
          .where(
            (r) =>
                _targets.contains(r.number) &&
                (r.run == BulkRun.done || r.run == BulkRun.failed),
          )
          .length,
    );
  }

  // --- downloads -----------------------------------------------------------

  Future<void> downloadReport() async {
    final text = buildBulkReport(state.rows, stopCode: state.stopCode);
    await _save(text, 'histoguessr-toplu-rapor-${_today()}.csv');
  }

  Future<void> downloadTemplate() =>
      _save(buildBulkTemplate(), 'histoguessr-toplu-sablon.csv');

  Future<void> _save(String csv, String name) async {
    final ok = await ref
        .read(shareActionsProvider)
        .saveFile(Uint8List.fromList(utf8WithBom(csv)), name, 'text/csv');
    if (!ref.mounted) return;
    state = state.copyWith(shareFailed: !ok);
  }

  String _today() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${two(n.month)}-${two(n.day)}';
  }
}
