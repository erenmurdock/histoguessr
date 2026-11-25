import '../../../core/upload/file_pick.dart';
import '../../../core/upload/image_dimensions.dart';
import '../../../core/upload/upload_rules.dart';
import '../image_form/image_form_state.dart';
import 'bulk_models.dart';

/// A chosen image file with what a header read found.
class BulkFileInfo {
  const BulkFileInfo({required this.handle, this.size, this.measured = false});

  final PickedFileHandle handle;

  /// Pixel size (EXIF orientation applied); null when unknown.
  final ImageSize? size;

  /// The header was read (size may still be null: unknown format).
  final bool measured;

  BulkFileInfo copyWith({ImageSize? size, bool? measured}) => BulkFileInfo(
    handle: handle,
    size: size ?? this.size,
    measured: measured ?? this.measured,
  );
}

/// Titles and source links of the pool (lower case, trimmed): the duplicate
/// check of the import. Never logged.
class PoolIndex {
  const PoolIndex({this.titles = const {}, this.urls = const {}});

  final Set<String> titles;
  final Set<String> urls;

  PoolIndex withAdded(String title, String? url) => PoolIndex(
    titles: {...titles, foldTitle(title)},
    urls: {...urls, if (url != null && url.trim().isNotEmpty) foldUrl(url)},
  );
}

String foldTitle(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String foldUrl(String raw) => raw.trim().toLowerCase();

/// File name key: case-insensitive, trimmed.
String fileKey(String name) => name.trim().toLowerCase();

/// Files by [fileKey]; more than one file under a key = ambiguous.
Map<String, List<BulkFileInfo>> indexFiles(List<BulkFileInfo> files) {
  final out = <String, List<BulkFileInfo>>{};
  for (final f in files) {
    out.putIfAbsent(fileKey(f.handle.name), () => []).add(f);
  }
  return out;
}

/// Matches every row with its file and the pool and recomputes its errors and
/// warnings (draft findings + file + duplicates). The run state and the
/// selection are kept; a row that was added already is left as it is.
List<BulkRow> evaluateRows(
  List<BulkRow> rows, {
  required Map<String, List<BulkFileInfo>> files,
  required PoolIndex pool,
}) {
  final seenFiles = <String>{};
  final seenTitles = <String>{};
  final seenUrls = <String>{};
  final out = <BulkRow>[];
  for (final row in rows) {
    final d = row.draft;
    if (row.run == BulkRun.done) {
      // Its own title and link now sit in the pool; keep what it was.
      out.add(row);
      final key = fileKey(d.fileName);
      if (key.isNotEmpty) seenFiles.add(key);
      continue;
    }
    final errors = [...d.errors];
    final warnings = [...d.warnings];

    final key = fileKey(d.fileName);
    BulkFileInfo? info;
    if (key.isNotEmpty) {
      final matches = files[key] ?? const [];
      if (matches.isEmpty) {
        errors.add(const BulkIssue('file', kind: BulkIssueKind.fileNotFound));
      } else if (matches.length > 1) {
        errors.add(const BulkIssue('file', kind: BulkIssueKind.fileAmbiguous));
      } else {
        info = matches.first;
      }
      if (!seenFiles.add(key)) {
        errors.add(
          const BulkIssue('file', kind: BulkIssueKind.fileDuplicateInCsv),
        );
      }
    }

    if (info != null) {
      if (info.handle.size > UploadRules.maxSourceBytes) {
        errors.add(const BulkIssue('file', kind: BulkIssueKind.sourceTooLarge));
      }
      final size = info.size;
      if (size != null) {
        if (size.longSide < draftMinLongSide) {
          errors.add(
            BulkIssue('file', kind: BulkIssueKind.tooSmall, detail: '$size'),
          );
        } else if (size.longSide < publishMinLongSide) {
          warnings.add(
            BulkIssue(
              'file',
              kind: BulkIssueKind.belowPublishSize,
              detail: '$size',
            ),
          );
        }
        if (ratioWarning(size.width, size.height)) {
          warnings.add(
            BulkIssue(
              'file',
              kind: BulkIssueKind.ratio,
              detail:
                  '${(visibleShareInGameFrame(size.width, size.height) * 100).round()}',
            ),
          );
        }
      } else if (info.measured) {
        warnings.add(const BulkIssue('file', kind: BulkIssueKind.sizeUnknown));
      }
    }

    final title = foldTitle(d.values.title);
    if (title.isNotEmpty) {
      if (pool.titles.contains(title)) {
        warnings.add(
          const BulkIssue(
            'internal_title',
            kind: BulkIssueKind.poolDuplicateTitle,
          ),
        );
      } else if (!seenTitles.add(title)) {
        warnings.add(
          const BulkIssue(
            'internal_title',
            kind: BulkIssueKind.csvDuplicateTitle,
          ),
        );
      }
    }
    if (d.values.kind == 'real') {
      final url = foldUrl(d.values.sourceUrl);
      if (url.isNotEmpty) {
        if (pool.urls.contains(url)) {
          warnings.add(
            const BulkIssue('source_url', kind: BulkIssueKind.poolDuplicateUrl),
          );
        } else if (!seenUrls.add(url)) {
          warnings.add(
            const BulkIssue('source_url', kind: BulkIssueKind.csvDuplicateUrl),
          );
        }
      }
    }

    out.add(
      row.copyWith(
        errors: errors,
        warnings: warnings,
        file: info?.handle,
        clearFile: info == null,
        size: info?.size,
        clearSize: info?.size == null,
        // An error row cannot stay selected.
        selected: errors.isEmpty ? row.selected : false,
      ),
    );
  }
  return out;
}

/// Files in the selection that no CSV row names (a general notice).
List<String> unusedFileNames(List<BulkFileInfo> files, List<BulkRow> rows) {
  final named = {for (final r in rows) fileKey(r.fileName)};
  return [
    for (final f in files)
      if (!named.contains(fileKey(f.handle.name))) f.handle.name,
  ];
}
