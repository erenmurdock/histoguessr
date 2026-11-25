import '../core/api/game_error.dart';
import '../features/admin/bulk_import/bulk_models.dart';
import 'admin_l10n.dart';
import 'app_localizations.dart';
import 'game_error_l10n.dart';

/// Texts of the bulk import screen (A8.4).
extension AdminBulkL10n on AppLocalizations {
  String bulkProblemText(BulkFileProblem p) => switch (p) {
    BulkFileProblem.notUtf8 => adminBulkProblemNotUtf8,
    BulkFileProblem.malformed => adminBulkProblemMalformed,
    BulkFileProblem.noHeader => adminBulkProblemNoHeader,
    BulkFileProblem.fileColumnMissing => adminBulkProblemFileColumn,
    BulkFileProblem.duplicateColumn => adminBulkProblemDuplicateColumn,
    BulkFileProblem.tooManyRows => adminBulkProblemTooManyRows,
    BulkFileProblem.tooManyFiles => adminBulkProblemTooManyFiles,
    BulkFileProblem.noRows => adminBulkProblemNoRows,
  };

  /// "column: text" for a finding (the column name is the CSV column).
  String bulkIssueText(BulkIssue i) {
    final form = i.form;
    final text = form != null
        ? adminFormIssueText(form)
        : switch (i.kind!) {
            BulkIssueKind.fileMissingCell => adminBulkIssueFileMissingCell,
            BulkIssueKind.fileNotFound => adminBulkIssueFileNotFound,
            BulkIssueKind.fileAmbiguous => adminBulkIssueFileAmbiguous,
            BulkIssueKind.fileDuplicateInCsv => adminBulkIssueFileDuplicate,
            BulkIssueKind.unknownEra => adminBulkIssueUnknownEra,
            BulkIssueKind.unknownRegion => adminBulkIssueUnknownRegion,
            BulkIssueKind.invalidKind => adminBulkIssueInvalidKind,
            BulkIssueKind.invalidBoolean => adminBulkIssueInvalidBoolean,
            BulkIssueKind.invalidTag => adminBulkIssueInvalidTag,
            BulkIssueKind.tooSmall => adminBulkIssueTooSmall(i.detail),
            BulkIssueKind.sourceTooLarge => adminBulkIssueSourceTooLarge,
            BulkIssueKind.belowPublishSize => adminBulkIssueBelowPublish(
              i.detail,
            ),
            BulkIssueKind.ratio => adminBulkIssueRatio(i.detail),
            BulkIssueKind.sizeUnknown => adminBulkIssueSizeUnknown,
            BulkIssueKind.answerIncomplete => adminBulkIssueAnswerIncomplete(
              i.detail,
            ),
            BulkIssueKind.ignoredAiFields => adminBulkIssueIgnoredAi(i.detail),
            BulkIssueKind.ignoredSourceFields => adminBulkIssueIgnoredSource(
              i.detail,
            ),
            BulkIssueKind.poolDuplicateTitle => adminBulkIssuePoolTitle,
            BulkIssueKind.poolDuplicateUrl => adminBulkIssuePoolUrl,
            BulkIssueKind.csvDuplicateTitle => adminBulkIssueCsvTitle,
            BulkIssueKind.csvDuplicateUrl => adminBulkIssueCsvUrl,
          };
    // Findings that already name their columns (or none) stand alone.
    if (i.column == 'answer' || i.column == 'file') return text;
    return adminBulkColumnLine(i.column, text);
  }

  /// Why a row failed, in words.
  String bulkFailureText(BulkFailure f) {
    switch (f.stage) {
      case BulkFailureStage.upload:
        return adminUploadErrorMessage(f.code);
      case BulkFailureStage.create:
        return adminImageErrorMessage(f.code);
      case BulkFailureStage.other:
        final e = f.error;
        return e is GameError ? messageFor(e) : adminImageErrorGeneric;
    }
  }
}
