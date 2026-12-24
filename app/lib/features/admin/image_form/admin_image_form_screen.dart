import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/app_router.dart';
import '../../../core/api/game_error.dart';
import '../../../core/map/coordinate_format.dart';
import '../../../core/map/geo_circle.dart';
import '../../../core/map/geo_point.dart';
import '../../../core/map/guess_map.dart';
import '../../../core/map/map_overlay.dart';
import '../../../core/map/map_regions.dart';
import '../../../core/providers.dart';
import '../../../core/storage/image_variant.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_opacity.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/admin_breadcrumb.dart';
import '../../../core/widgets/admin_file_checks_card.dart';
import '../../../core/widgets/admin_form_field.dart';
import '../../../core/widgets/admin_image_preview.dart';
import '../../../core/widgets/admin_location_editor.dart';
import '../../../core/widgets/admin_notice.dart';
import '../../../core/widgets/admin_scaffold.dart';
import '../../../core/widgets/admin_section_card.dart';
import '../../../core/widgets/admin_tag_chip.dart';
import '../../../core/widgets/admin_unsaved_dialog.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/pool_badge.dart';
import '../../../core/widgets/segmented_control.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../l10n/admin_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/game_error_l10n.dart';
import '../../../l10n/play_setup_l10n.dart';
import '../../../l10n/where_card_labels_l10n.dart';
import '../../guess/guess_providers.dart';
import '../../play_setup/play_setup_controller.dart';
import '../admin_providers.dart';
import '../admin_shell.dart';
import '../draft_delete.dart';
import 'image_form_answer.dart';
import 'image_form_controller.dart';
import 'image_form_state.dart';

/// `/admin/gorsel/yeni` and `/admin/gorsel/:id` (A8.3c-1): the admin image
/// form: image + file checks on the left, Basics / Time / Source on the right.
/// Behind [AdminGate]; the server checks the role and the MFA level again on
/// every call. Only "Save as draft" works yet; the checks here are help for the
/// person typing, the server decides. "Save as draft" sends the draft fields
/// and, once it is complete, the answer (A8.3c-2a).
class AdminImageFormScreen extends ConsumerStatefulWidget {
  const AdminImageFormScreen({super.key, this.imageId, this.carried});

  /// Null = a new image.
  final String? imageId;

  /// Answer values typed on the "new image" page, carried over to the page of
  /// the image that was just created when the answer was still incomplete.
  final ImageFormValues? carried;

  @override
  ConsumerState<AdminImageFormScreen> createState() =>
      _AdminImageFormScreenState();
}

class _AdminImageFormScreenState extends ConsumerState<AdminImageFormScreen> {
  final _title = TextEditingController();
  final _country = TextEditingController();
  final _yearMin = TextEditingController();
  final _yearMax = TextEditingController();
  final _sourceUrl = TextEditingController();
  final _sourceName = TextEditingController();
  final _author = TextEditingController();
  final _licenseOther = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _radius = TextEditingController();
  final _locationLabelTr = TextEditingController();
  final _locationLabelEn = TextEditingController();
  final _resultTitleTr = TextEditingController();
  final _resultTitleEn = TextEditingController();
  final _aiModel = TextEditingController();
  final _aiDate = TextEditingController();
  final _aiPrompt = TextEditingController();
  final _storyTr = TextEditingController();
  final _storyEn = TextEditingController();
  final _storyUrl = TextEditingController();
  final _tagInput = TextEditingController();

  /// [hintSlots] cards x (title TR, title EN, text TR, text EN).
  final List<List<TextEditingController>> _hintCtrls = [
    for (var i = 0; i < hintSlots; i++)
      [for (var k = 0; k < 4; k++) TextEditingController()],
  ];

  /// Why the typed tag was not added (help text, cleared when typing).
  TagProblem? _tagProblem;

  /// One map instance for the form (the game's map abstraction).
  final GuessMapController _mapController = GuessMapController();

  /// The pin shown while the fields hold something that is not a coordinate
  /// (a half typed value never moves the map).
  GeoPoint? _lastPin;

  /// Opening camera: the region while there is no pin, then frozen so that a
  /// click or typing never moves the camera.
  MapBounds? _frozenBounds;
  GeoPoint? _ringCenter;
  double? _ringRadius;
  List<GeoPoint>? _ring;

  /// The values the inputs were last synchronised with, so a change that
  /// came from the controller (load, save) is told from the user's typing.
  ImageFormValues _synced = const ImageFormValues();

  /// "Other" is chosen in the licence select.
  bool _licenseIsOther = false;

  /// "Draft saved" notice; cleared by the next edit.
  bool _justSaved = false;
  bool _leaving = false;

  /// A8.5: a permanent delete is running / was refused (shown under the
  /// buttons; the page is left on success).
  bool _deleting = false;
  String? _deleteMessage;

  ImageFormController get _ctrl =>
      ref.read(imageFormControllerProvider(widget.imageId).notifier);

  @override
  void initState() {
    super.initState();
    if (widget.imageId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ctrl.load(carried: widget.carried);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _country,
      _yearMin,
      _yearMax,
      _sourceUrl,
      _sourceName,
      _author,
      _licenseOther,
      _lat,
      _lng,
      _radius,
      _locationLabelTr,
      _locationLabelEn,
      _resultTitleTr,
      _resultTitleEn,
      _aiModel,
      _aiDate,
      _aiPrompt,
      _storyTr,
      _storyEn,
      _storyUrl,
      _tagInput,
      for (final row in _hintCtrls) ...row,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pushToInputs(ImageFormValues v) {
    void set(TextEditingController c, String text) {
      if (c.text != text) c.text = text;
    }

    set(_title, v.title);
    set(_country, v.countryCode);
    set(_yearMin, v.yearMin);
    set(_yearMax, v.yearMax);
    set(_sourceUrl, v.sourceUrl);
    set(_sourceName, v.sourceName);
    set(_author, v.author);
    set(_lat, v.lat);
    set(_lng, v.lng);
    set(_radius, v.radius);
    set(_locationLabelTr, v.locationLabelTr);
    set(_locationLabelEn, v.locationLabelEn);
    set(_resultTitleTr, v.resultTitleTr);
    set(_resultTitleEn, v.resultTitleEn);
    set(_aiModel, v.aiModel);
    set(_aiDate, v.aiGeneratedOn);
    set(_aiPrompt, v.aiPrompt);
    set(_storyTr, v.storyTr);
    set(_storyEn, v.storyEn);
    set(_storyUrl, v.storySourceUrl);
    for (var i = 0; i < hintSlots; i++) {
      final h = v.hints[i];
      set(_hintCtrls[i][0], h.titleTr);
      set(_hintCtrls[i][1], h.titleEn);
      set(_hintCtrls[i][2], h.bodyTr);
      set(_hintCtrls[i][3], h.bodyEn);
    }
    final known = imageFormLicenses.contains(v.license);
    _licenseIsOther = v.license.isNotEmpty && !known;
    set(_licenseOther, _licenseIsOther ? v.license : '');
    _synced = v;
  }

  /// The user typed or chose something.
  void _changed({
    String? kind,
    Object? eraId = _keepValue,
    Object? regionId = _keepValue,
    String? license,
    bool? aiClothing,
    bool? aiArchitecture,
    bool? aiObjectsText,
    List<String>? tags,
  }) {
    final current = ref.read(imageFormControllerProvider(widget.imageId));
    final base = current.values;
    final next = base.copyWith(
      kind: kind,
      eraId: eraId,
      regionId: regionId,
      countryCode: _country.text.trim().toUpperCase(),
      title: _title.text,
      yearMin: _yearMin.text,
      yearMax: _yearMax.text,
      sourceUrl: _sourceUrl.text,
      sourceName: _sourceName.text,
      author: _author.text,
      lat: _lat.text,
      lng: _lng.text,
      radius: _radius.text,
      locationLabelTr: _locationLabelTr.text,
      locationLabelEn: _locationLabelEn.text,
      resultTitleTr: _resultTitleTr.text,
      resultTitleEn: _resultTitleEn.text,
      aiModel: _aiModel.text,
      aiPrompt: _aiPrompt.text,
      aiGeneratedOn: _aiDate.text,
      aiClothing: aiClothing,
      aiArchitecture: aiArchitecture,
      aiObjectsText: aiObjectsText,
      hints: [
        for (final row in _hintCtrls)
          HintDraft(
            titleTr: row[0].text,
            titleEn: row[1].text,
            bodyTr: row[2].text,
            bodyEn: row[3].text,
          ),
      ],
      storyTr: _storyTr.text,
      storyEn: _storyEn.text,
      storySourceUrl: _storyUrl.text,
      tags: tags,
      license: license ?? (_licenseIsOther ? _licenseOther.text : base.license),
    );
    _synced = next;
    if (_justSaved) setState(() => _justSaved = false);
    _ctrl.setValues(next);
  }

  /// Leaves for [location]; a form with unsaved changes asks first.
  Future<void> _go(String location) async {
    final dirty = ref.read(imageFormControllerProvider(widget.imageId)).dirty;
    if (dirty && !await _confirmLeave()) return;
    if (!mounted) return;
    setState(() => _leaving = true);
    context.go(location);
  }

  Future<bool> _confirmLeave() {
    final l = AppLocalizations.of(context);
    return showAdminUnsavedDialog(
      context,
      title: l.adminFormUnsavedTitle,
      body: l.adminFormUnsavedBody,
      leaveLabel: l.adminFormLeave,
      stayLabel: l.adminFormStay,
    );
  }

  String _errorText(AppLocalizations l, GameError e) =>
      e is AdminImageError ? l.adminImageErrorMessage(e.code) : l.messageFor(e);

  String _loadErrorText(AppLocalizations l, Object error) =>
      _errorText(l, GameError.fromException(error));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final id = widget.imageId;
    final provider = imageFormControllerProvider(id);
    final form = ref.watch(provider);

    ref.listen(provider, (prev, next) {
      if (next.values != _synced) _pushToInputs(next.values);
      if (prev?.phase == ImageFormPhase.saving &&
          next.phase == ImageFormPhase.ready &&
          next.saveError == null) {
        setState(() => _justSaved = true);
      }
      final newId = next.savedId;
      if (newId != null && prev?.savedId != newId) {
        context.go(
          AppRoutes.adminImage(newId),
          extra: next.carryAnswer ? next.values : null,
        );
      }
      final problem = next.saveError ?? _asGameError(next.loadError);
      if (problem != null && problem != prev?.saveError) {
        if (problem is AdminRequired) context.go(AppRoutes.home);
        if (problem is MfaRequired) ref.invalidate(adminStatusProvider);
      }
    });

    final detail = form.detail;
    final crumbLabel = id == null
        ? l.adminFormTitleNew
        : 'HG-${id.length > 8 ? id.substring(0, 8) : id}';
    final title = id == null
        ? l.adminFormTitleNew
        : (detail?.internalTitle ?? crumbLabel);

    return PopScope(
      canPop: !form.dirty || _leaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          setState(() => _leaving = true);
          context.go(AppRoutes.admin);
        }
      },
      child: AdminScaffold(
        sidebar: (horizontal) =>
            adminSidebarFor(l, horizontal: horizontal, go: _go),
        above: AdminBreadcrumb(
          label: l.adminFormBreadcrumbLabel,
          crumbs: [
            AdminCrumb(
              label: l.adminNavImages,
              onTap: () => _go(AppRoutes.admin),
            ),
            AdminCrumb(label: crumbLabel),
          ],
        ),
        title: title,
        titleBadge: detail == null
            ? null
            : _statusBadge(l, detail.isArchived ? 'archived' : detail.status),
        action: _actions(l, form),
        child: _body(l, form),
      ),
    );
  }

  GameError? _asGameError(Object? e) =>
      e == null ? null : GameError.fromException(e);

  Widget _statusBadge(AppLocalizations l, String status) {
    final label = l.adminImageStatus(status);
    return switch (status) {
      'published' => PoolBadge.published(label: label),
      'review' => PoolBadge.review(label: label),
      _ => PoolBadge.draft(label: label),
    };
  }

  /// Status steps (A8.3c-3). Which buttons show follows the server's
  /// transitions: draft -> review / published / archived, review -> draft /
  /// published / archived, published -> draft / archived (not while a daily
  /// challenge needs it), archived -> draft only.
  Widget _actions(AppLocalizations l, ImageFormState form) {
    final d = form.detail;
    final saving = form.phase == ImageFormPhase.saving;
    final busy = form.busy;
    final save = AppButton(
      label: saving ? l.adminFormSaving : l.adminFormSaveDraft,
      variant: AppButtonVariant.secondary,
      size: AppButtonSize.cta,
      onPressed: form.canSave && !(d?.isArchived ?? false)
          ? _ctrl.saveDraft
          : null,
    );
    if (d == null) {
      // A new image has no status yet: only the draft save.
      return Wrap(
        spacing: AppSpacing.s10,
        runSpacing: AppSpacing.s10,
        children: [
          save,
          AppButton(
            label: l.adminFormToReview,
            variant: AppButtonVariant.tonal,
            size: AppButtonSize.cta,
            onPressed: null,
          ),
          AppButton(
            label: l.adminFormPublish,
            size: AppButtonSize.cta,
            onPressed: null,
          ),
        ],
      );
    }
    if (d.isArchived) {
      return Wrap(
        spacing: AppSpacing.s10,
        runSpacing: AppSpacing.s10,
        children: [
          AppButton(
            label: l.adminFormRestore,
            variant: AppButtonVariant.tonal,
            size: AppButtonSize.cta,
            onPressed: busy ? null : () => _changeStatus(form, 'draft'),
          ),
        ],
      );
    }
    final published = d.isPublished;
    // Taking an image down is refused by the server while a daily needs it.
    final dailyBlocked = published && d.dailyLocked;
    final publishBlock = _publishBlock(l, form);
    final note = dailyBlocked ? l.adminFormPublishBlockedDaily : publishBlock;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Wrap(
          spacing: AppSpacing.s10,
          runSpacing: AppSpacing.s10,
          alignment: WrapAlignment.end,
          children: [
            save,
            if (d.status == 'draft')
              AppButton(
                label: l.adminFormToReview,
                variant: AppButtonVariant.tonal,
                size: AppButtonSize.cta,
                onPressed: busy ? null : () => _changeStatus(form, 'review'),
              )
            else
              AppButton(
                label: l.adminFormToDraft,
                variant: AppButtonVariant.tonal,
                size: AppButtonSize.cta,
                onPressed: busy || dailyBlocked
                    ? null
                    : () => _changeStatus(form, 'draft'),
              ),
            if (!published)
              AppButton(
                label: l.adminFormPublish,
                size: AppButtonSize.cta,
                onPressed: busy || publishBlock != null
                    ? null
                    : () => _changeStatus(form, 'published'),
              ),
            AppButton(
              label: l.adminFormArchive,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.cta,
              onPressed: busy || dailyBlocked
                  ? null
                  : () => _changeStatus(form, 'archived'),
            ),
            // A8.5: only a draft (not archived, not review, not published);
            // the server also refuses when it was ever published or played.
            if (d.status == 'draft')
              AppButton(
                label: _deleting ? l.adminDeleteBusy : l.adminFormDelete,
                variant: AppButtonVariant.dangerText,
                size: AppButtonSize.cta,
                leadingIcon: LucideIcons.trash2,
                onPressed: busy || _deleting ? null : () => _deleteDraft(d.id),
              ),
          ],
        ),
        if (_deleteMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s8),
            child: AdminNotice(message: _deleteMessage!),
          ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s8),
            child: Text(
              note,
              key: const ValueKey('publish-blocked-note'),
              textAlign: TextAlign.end,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textMuted,
              ),
            ),
          ),
      ],
    );
  }

  /// Why "Publish" is closed, as a visible sentence; null = it can be
  /// pressed. The server decides again when it is.
  String? _publishBlock(AppLocalizations l, ImageFormState form) {
    final d = form.detail;
    if (d == null || d.isPublished) return null;
    if (form.dirty) return l.adminFormPublishBlockedDirty;
    if (d.publishProblems.isEmpty) return null;
    final shown = [
      for (final c in d.publishProblems.take(2))
        l.adminPublishRuleText(c, problem: true),
    ];
    final more = d.publishProblems.length - shown.length;
    return l.adminFormPublishBlockedNote(
      more > 0 ? '${shown.join('; ')} (+$more)' : shown.join('; '),
    );
  }

  /// A status button: unsaved changes first ask to save (nothing is saved
  /// silently); taking a published image down and archiving ask to confirm.
  Future<void> _changeStatus(ImageFormState form, String status) async {
    final l = AppLocalizations.of(context);
    final d = form.detail;
    if (d == null) return;
    if (form.dirty) {
      await showAdminConfirmDialog(
        context,
        title: l.adminFormSaveFirstTitle,
        body: l.adminFormSaveFirstBody,
        confirmLabel: l.adminFormOk,
      );
      return;
    }
    if (status == 'archived') {
      final ok = await showAdminConfirmDialog(
        context,
        title: l.adminFormArchiveConfirmTitle,
        body: d.isPublished
            ? l.adminFormArchiveConfirmBodyPublished
            : l.adminFormArchiveConfirmBody,
        confirmLabel: l.adminFormArchive,
        cancelLabel: l.adminFormCancel,
      );
      if (!ok || !mounted) return;
    } else if (status == 'draft' && d.isPublished) {
      final ok = await showAdminConfirmDialog(
        context,
        title: l.adminFormToDraftConfirmTitle,
        body: l.adminFormToDraftConfirmBody,
        confirmLabel: l.adminFormToDraft,
        cancelLabel: l.adminFormCancel,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _justSaved = false);
    await _ctrl.setStatus(status);
  }

  /// "Delete permanently" (A8.5): confirmed, then one image goes through the
  /// same server call as the bulk delete in the pool. Unsaved edits need no
  /// save first: they go with the image. On success the pool opens.
  Future<void> _deleteDraft(String id) async {
    final l = AppLocalizations.of(context);
    final ok = await showAdminConfirmDialog(
      context,
      title: l.adminDeleteConfirmTitle,
      body: l.adminDeleteConfirmBody(1),
      confirmLabel: l.adminDeleteConfirmAction,
      cancelLabel: l.adminFormCancel,
    );
    if (!ok || !mounted) return;
    setState(() {
      _deleting = true;
      _deleteMessage = null;
    });
    String? message;
    var gone = false;
    try {
      final result = await deleteDraftImages(
        ProviderScope.containerOf(context, listen: false),
        [id],
      );
      gone = result.deleted.contains(id);
      if (!gone) message = deleteResultMessage(l, result);
    } on Object catch (e) {
      final error = GameError.fromException(e);
      message = error is AdminImageError
          ? l.adminImageErrorMessage(error.code)
          : l.messageFor(error);
    }
    if (!mounted) return;
    if (gone) {
      setState(() => _leaving = true);
      context.go(AppRoutes.admin);
      return;
    }
    setState(() {
      _deleting = false;
      _deleteMessage = message;
    });
  }

  /// "Reload": unsaved changes are lost, so they are confirmed first.
  Future<void> _reloadConfirmed() async {
    final form = ref.read(imageFormControllerProvider(widget.imageId));
    if (form.dirty) {
      final l = AppLocalizations.of(context);
      final ok = await showAdminConfirmDialog(
        context,
        title: l.adminFormReloadConfirmTitle,
        body: l.adminFormReloadConfirmBody,
        confirmLabel: l.adminFormReloadConfirm,
        cancelLabel: l.adminFormCancel,
      );
      if (!ok || !mounted) return;
    }
    await _ctrl.reload();
  }

  List<AdminFileCheck> _publishChecks(AppLocalizations l, ImageFormState form) {
    final d = form.detail!;
    return [
      for (final code in publishRuleCodes(d.kind))
        AdminFileCheck(
          text: l.adminPublishRuleText(
            code,
            problem: d.publishProblems.contains(code),
          ),
          ok: !d.publishProblems.contains(code),
        ),
    ];
  }

  Widget _body(AppLocalizations l, ImageFormState form) {
    if (form.phase == ImageFormPhase.loading) return const _FormSkeleton();
    if (form.phase == ImageFormPhase.failed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminNotice(message: _loadErrorText(l, form.loadError!)),
          const SizedBox(height: AppSpacing.s16),
          AppButton(label: l.adminRetry, onPressed: _ctrl.load),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.s20;
        final wide =
            constraints.maxWidth >=
            AppSizes.adminFormLeftColumn + gap + AppSizes.adminFormRightColumn;
        final left = _leftColumn(l, form);
        final right = _rightColumn(l, form);
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: gap),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: AppSizes.adminFormLeftColumn, child: left),
            const SizedBox(width: gap),
            Expanded(child: right),
          ],
        );
      },
    );
  }

  // --- left column --------------------------------------------------------

  ImageProvider? _imageFor(ImageFormState form) {
    final key = form.storageKey;
    if (key == null) return null;
    try {
      final uri = ref
          .read(imageUrlBuilderProvider)
          .urlFor(key, variant: ImageVariant.full);
      return ref.read(guessImageProviderProvider)(uri);
    } on Object {
      return null; // bad key or no base address: the empty box stays
    }
  }

  List<AdminFileCheck> _checks(AppLocalizations l, ImageFormState form) {
    final w = form.width;
    final h = form.height;
    if (w == null || h == null) return const [];
    final long = w > h ? w : h;
    final up = form.upload;
    return [
      AdminFileCheck(
        text: l.adminFormCheckSize(w, h),
        ok: long >= draftMinLongSide,
      ),
      AdminFileCheck(text: l.adminFormCheckFormat, ok: true),
      AdminFileCheck(text: l.adminFormCheckThumb, ok: true),
      if (up?.bytesFull != null && up?.bytesThumb != null)
        AdminFileCheck(
          text: l.adminFormCheckBytes(
            _bytes(up!.bytesFull!),
            _bytes(up.bytesThumb!),
          ),
          ok: true,
        ),
      AdminFileCheck(
        text: l.adminFormCheckDraftMin,
        ok: long >= draftMinLongSide,
      ),
      AdminFileCheck(
        text: l.adminFormCheckPublishMin,
        ok: long >= publishMinLongSide,
      ),
      // A warning only: the game crops the photo into its 3:2 frame.
      AdminFileCheck(
        text: ratioWarning(w, h)
            ? l.adminFormCheckRatio(
                (visibleShareInGameFrame(w, h) * 100).round(),
              )
            : l.adminFormCheckRatioOk,
        ok: !ratioWarning(w, h),
      ),
    ];
  }

  static String _bytes(int n) => n >= 1024 * 1024
      ? '${(n / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(n / 1024).round()} KB';

  Widget _leftColumn(AppLocalizations l, ImageFormState form) {
    final locked =
        (form.detail?.coreLocked ?? false) ||
        (form.detail?.isArchived ?? false);
    final uploading = form.phase == ImageFormPhase.uploading;
    final hasImage = form.storageKey != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminImagePreview(
          image: _imageFor(form),
          previewLabel: l.adminFormPreviewLabel,
          emptyLabel: l.adminFormEmptyImage,
          buttonLabel: hasImage ? l.adminFormChangeImage : l.adminFormPickImage,
          busy: uploading,
          busyLabel: l.adminFormPreparing,
          onPick: locked || form.busy ? null : _ctrl.pickFile,
        ),
        if (form.uploadError != null) ...[
          const SizedBox(height: AppSpacing.s14),
          AdminNotice(message: l.adminUploadErrorMessage(form.uploadError!)),
        ],
        const SizedBox(height: AppSpacing.s14),
        AdminFileChecksCard(
          title: l.adminFormChecksTitle,
          emptyText: l.adminFormChecksEmpty,
          okLabel: l.adminFormCheckPassed,
          notOkLabel: l.adminFormCheckFailed,
          checks: _checks(l, form),
        ),
        if (form.detail != null) ...[
          const SizedBox(height: AppSpacing.s14),
          AdminFileChecksCard(
            title: l.adminFormPublishCheckTitle,
            okLabel: l.adminFormCheckPassed,
            notOkLabel: l.adminFormCheckFailed,
            checks: _publishChecks(l, form),
            note: form.dirty ? l.adminFormPublishCheckStale : null,
          ),
        ],
      ],
    );
  }

  // --- right column -------------------------------------------------------

  String? _issue(
    AppLocalizations l,
    ImageFormState form,
    ImageFormField field,
    Map<ImageFormField, ImageFormIssue> issues, {
    bool whenEmpty = false,
    List<AnswerPart> parts = const [],
  }) {
    final serverError = form.saveError;
    if (serverError != null && form.errorField == field) {
      return _errorText(l, serverError);
    }
    final issue = issues[field];
    if (issue == null) {
      // An answer piece that is still empty, after a save was tried.
      if (form.showIssues && parts.any(form.answerMissing.contains)) {
        return l.adminFormIssueAnswerRequired;
      }
      return null;
    }
    // Required-but-empty only after a save attempt; format problems at once.
    final required =
        issue == ImageFormIssue.titleRequired ||
        issue == ImageFormIssue.eraRequired ||
        issue == ImageFormIssue.regionRequired ||
        (issue == ImageFormIssue.countryFormat &&
            form.values.countryCode.trim().isEmpty);
    if (required && !form.showIssues && !whenEmpty) return null;
    return l.adminFormIssueText(issue);
  }

  Widget _rightColumn(AppLocalizations l, ImageFormState form) {
    final v = form.values;
    final archived = form.detail?.isArchived ?? false;
    // Core fields are locked on published / played images; an archived image
    // is read only as a whole.
    final locked = (form.detail?.coreLocked ?? false) || archived;
    final enabled = !form.busy && !archived;
    final options = ref.watch(filterOptionsProvider).value;
    final issues = checkImageForm(v);
    String? issue(ImageFormField f, [List<AnswerPart> parts = const []]) =>
        _issue(l, form, f, issues, parts: parts);
    final answerLocked = locked;
    final pin = _currentPin(v);
    final radiusKm = parseDecimal(v.radius);

    final pageError = form.saveError != null && form.errorField == null
        ? form.saveError
        : null;
    final conflict =
        pageError is AdminImageError && pageError.code == 'stale_image';
    final needsReload =
        pageError is AdminImageError &&
        const {'image_archived', 'image_locked'}.contains(pageError.code);

    final eraOptions = [
      for (final e in options?.eraIds ?? <String>[])
        AdminSelectOption<String>(value: e, label: l.eraName(e)),
      // A stored value that is no longer active stays selectable.
      if (v.eraId != null && !(options?.eraIds.contains(v.eraId) ?? true))
        AdminSelectOption<String>(value: v.eraId!, label: l.eraName(v.eraId!)),
    ];
    final regionOptions = [
      for (final r in options?.regionIds ?? <String>[])
        AdminSelectOption<String>(value: r, label: l.regionName(r)),
      if (v.regionId != null &&
          !(options?.regionIds.contains(v.regionId) ?? true))
        AdminSelectOption<String>(
          value: v.regionId!,
          label: l.regionName(v.regionId!),
        ),
    ];
    final licenseValue = _licenseIsOther
        ? _otherLicense
        : (imageFormLicenses.contains(v.license) ? v.license : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_justSaved)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
            child: AdminNotice(
              message: form.statusChanged
                  ? l.adminFormStatusChanged
                  : l.adminFormSavedNotice,
              isError: false,
            ),
          ),
        if (conflict)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
            child: AdminNotice(
              key: const ValueKey('conflict-notice'),
              message:
                  '${l.adminFormConflictNotice} '
                  '${_errorText(l, pageError)}',
              isError: false,
              actionLabel: l.adminFormReload,
              onAction: _reloadConfirmed,
            ),
          ),
        if (archived)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
            child: AdminNotice(
              key: const ValueKey('archived-notice'),
              message: l.adminFormArchivedNotice,
              isError: false,
            ),
          ),
        if (pageError != null && !conflict)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
            child: AdminNotice(
              message: _errorText(l, pageError),
              actionLabel: needsReload ? l.adminFormReload : null,
              onAction: needsReload ? _ctrl.reload : null,
            ),
          ),
        if (locked && !archived)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
            child: AdminNotice(message: l.adminFormCoreLocked, isError: false),
          ),
        if (form.answerNoteVisible)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
            child: AdminNotice(
              message: l.adminFormAnswerMissing(
                form.answerMissing.map(l.adminAnswerPartName).join(', '),
              ),
              isError: false,
            ),
          ),
        if (form.answerInvalidNoteVisible)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
            child: AdminNotice(
              message: l.adminFormAnswerInvalid(
                form.answerInvalid.map(l.adminInvalidPartName).join(', '),
              ),
            ),
          ),
        AdminSectionCard(
          title: l.adminFormSectionBasics,
          child: AdminFieldGrid(
            children: [
              AdminFieldSpan(
                child: AdminFormField(
                  label: l.adminFormFieldTitle,
                  help: l.adminFormFieldTitleHelp,
                  error: issue(ImageFormField.title),
                  child: AdminTextInput(
                    controller: _title,
                    semanticLabel: l.adminFormFieldTitle,
                    enabled: enabled,
                    hasError: issue(ImageFormField.title) != null,
                    maxLength: 200,
                    onChanged: (_) => _changed(),
                  ),
                ),
              ),
              AdminFieldSpan(
                child: AdminFormField(
                  label: l.adminFormFieldKind,
                  error: issue(ImageFormField.kind),
                  child: SegmentedControl<String>(
                    semanticLabel: l.adminFormFieldKind,
                    value: v.kind,
                    onChanged: enabled && !locked
                        ? (k) => _changed(kind: k)
                        : null,
                    options: [
                      SegmentedOption(
                        value: 'real',
                        label: l.adminFormKindReal,
                      ),
                      SegmentedOption(value: 'ai', label: l.adminFormKindAi),
                    ],
                  ),
                ),
              ),
              AdminFormField(
                label: l.adminFormFieldEra,
                error: issue(ImageFormField.era),
                child: AdminSelect<String>(
                  semanticLabel: l.adminFormFieldEra,
                  hint: l.adminFormSelectHint,
                  options: eraOptions,
                  value: v.eraId,
                  hasError: issue(ImageFormField.era) != null,
                  onChanged: enabled && !locked
                      ? (e) => _changed(eraId: e)
                      : null,
                ),
              ),
              AdminFormField(
                label: l.adminFormFieldRegion,
                error: issue(ImageFormField.region),
                child: AdminSelect<String>(
                  semanticLabel: l.adminFormFieldRegion,
                  hint: l.adminFormSelectHint,
                  options: regionOptions,
                  value: v.regionId,
                  hasError: issue(ImageFormField.region) != null,
                  onChanged: enabled && !locked
                      ? (r) => _changed(regionId: r)
                      : null,
                ),
              ),
              AdminFormField(
                label: l.adminFormFieldCountry,
                help: l.adminFormFieldCountryHelp,
                error: issue(ImageFormField.country),
                child: AdminTextInput(
                  controller: _country,
                  semanticLabel: l.adminFormFieldCountry,
                  enabled: enabled,
                  hasError: issue(ImageFormField.country) != null,
                  maxLength: 2,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z]')),
                    _UpperCaseFormatter(),
                  ],
                  onChanged: (_) => _changed(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        AdminSectionCard(
          title: l.adminFormSectionTime,
          description: l.adminFormTimeDescription,
          child: AdminFormField(
            label: '${l.adminFormFieldYearMin} / ${l.adminFormFieldYearMax}',
            error: issue(ImageFormField.years, const [
              AnswerPart.yearMin,
              AnswerPart.yearMax,
            ]),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AdminTextInput(
                    controller: _yearMin,
                    semanticLabel: l.adminFormFieldYearMin,
                    enabled: enabled && !locked,
                    hasError: issue(ImageFormField.years) != null,
                    bold: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    inputFormatters: [_yearFormatter],
                    onChanged: (_) => _changed(),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: AdminTextInput(
                    controller: _yearMax,
                    semanticLabel: l.adminFormFieldYearMax,
                    enabled: enabled && !locked,
                    hasError: issue(ImageFormField.years) != null,
                    bold: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    inputFormatters: [_yearFormatter],
                    onChanged: (_) => _changed(),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        _locationCard(l, form, issue, pin, radiusKm, answerLocked, enabled),
        const SizedBox(height: AppSpacing.s16),
        AdminSectionCard(
          title: l.adminFormSectionSource,
          child: v.isAi
              ? _aiFields(l, form, issue, enabled)
              : AdminFieldGrid(
                  children: [
                    AdminFieldSpan(
                      child: AdminFormField(
                        label: l.adminFormFieldSourceUrl,
                        error: issue(ImageFormField.sourceUrl, const [
                          AnswerPart.sourceUrl,
                        ]),
                        child: AdminTextInput(
                          controller: _sourceUrl,
                          semanticLabel: l.adminFormFieldSourceUrl,
                          enabled: enabled,
                          hasError:
                              issue(ImageFormField.sourceUrl, const [
                                AnswerPart.sourceUrl,
                              ]) !=
                              null,
                          keyboardType: TextInputType.url,
                          onChanged: (_) => _changed(),
                        ),
                      ),
                    ),
                    AdminFormField(
                      label: l.adminFormFieldSourceName,
                      error: issue(ImageFormField.sourceName),
                      child: AdminTextInput(
                        controller: _sourceName,
                        semanticLabel: l.adminFormFieldSourceName,
                        enabled: enabled,
                        hasError: issue(ImageFormField.sourceName) != null,
                        onChanged: (_) => _changed(),
                      ),
                    ),
                    AdminFormField(
                      label: l.adminFormFieldAuthor,
                      error: issue(ImageFormField.author, const [
                        AnswerPart.author,
                      ]),
                      child: AdminTextInput(
                        controller: _author,
                        semanticLabel: l.adminFormFieldAuthor,
                        enabled: enabled,
                        hasError:
                            issue(ImageFormField.author, const [
                              AnswerPart.author,
                            ]) !=
                            null,
                        onChanged: (_) => _changed(),
                      ),
                    ),
                    AdminFormField(
                      label: l.adminFormFieldLicense,
                      error: issue(ImageFormField.license, const [
                        AnswerPart.license,
                      ]),
                      child: AdminSelect<String>(
                        semanticLabel: l.adminFormFieldLicense,
                        hint: l.adminFormSelectHint,
                        hasError:
                            issue(ImageFormField.license, const [
                              AnswerPart.license,
                            ]) !=
                            null,
                        value: licenseValue,
                        onChanged: enabled ? _chooseLicense : null,
                        options: [
                          for (final name in imageFormLicenses)
                            AdminSelectOption(value: name, label: name),
                          AdminSelectOption(
                            value: _otherLicense,
                            label: l.adminFormLicenseOther,
                          ),
                        ],
                      ),
                    ),
                    if (_licenseIsOther)
                      AdminFormField(
                        label: l.adminFormFieldLicenseOther,
                        child: AdminTextInput(
                          controller: _licenseOther,
                          semanticLabel: l.adminFormFieldLicenseOther,
                          enabled: enabled,
                          onChanged: (_) => _changed(),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: AppSpacing.s16),
        _hintsCard(l, form, issue, enabled),
        const SizedBox(height: AppSpacing.s16),
        _storyCard(l, form, issue, enabled),
        const SizedBox(height: AppSpacing.s16),
        _tagsCard(l, form, issue, enabled),
      ],
    );
  }

  // --- AI, hints, story, tags (A8.3c-2b) ------------------------------------

  Widget _aiFields(
    AppLocalizations l,
    ImageFormState form,
    String? Function(ImageFormField, [List<AnswerPart>]) issue,
    bool enabled,
  ) {
    final v = form.values;
    final modelIssue = issue(ImageFormField.aiModel, const [
      AnswerPart.aiModel,
    ]);
    final dateIssue = issue(ImageFormField.aiDate, const [AnswerPart.aiDate]);
    final promptIssue = issue(ImageFormField.aiPrompt, const [
      AnswerPart.aiPrompt,
    ]);
    final checksIssue = issue(ImageFormField.aiChecks);
    return AdminFieldGrid(
      children: [
        AdminFormField(
          label: l.adminFormFieldAiModel,
          error: modelIssue,
          child: AdminTextInput(
            controller: _aiModel,
            semanticLabel: l.adminFormFieldAiModel,
            enabled: enabled,
            hasError: modelIssue != null,
            onChanged: (_) => _changed(),
          ),
        ),
        AdminFormField(
          label: l.adminFormFieldAiDate,
          help: l.adminFormFieldAiDateHelp,
          error: dateIssue,
          child: AdminTextInput(
            controller: _aiDate,
            semanticLabel: l.adminFormFieldAiDate,
            enabled: enabled,
            hasError: dateIssue != null,
            maxLength: 10,
            keyboardType: TextInputType.datetime,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
            ],
            onChanged: (_) => _changed(),
          ),
        ),
        AdminFieldSpan(
          child: AdminFormField(
            label: l.adminFormFieldAiPrompt,
            error: promptIssue,
            child: AdminTextArea(
              controller: _aiPrompt,
              semanticLabel: l.adminFormFieldAiPrompt,
              enabled: enabled,
              hasError: promptIssue != null,
              minLines: 3,
              onChanged: (_) => _changed(),
            ),
          ),
        ),
        AdminFieldSpan(
          child: Semantics(
            container: true,
            label: l.adminFormAiChecksLegend,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s14,
                vertical: AppSpacing.s12,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(
                  color: checksIssue != null
                      ? AppColors.danger
                      : AppColors.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.adminFormAiChecksLegend,
                    style: AppTextStyles.adminFieldLabel,
                  ),
                  AdminCheckbox(
                    label: l.adminFormAiCheckClothing,
                    value: v.aiClothing,
                    onChanged: enabled ? (b) => _changed(aiClothing: b) : null,
                  ),
                  AdminCheckbox(
                    label: l.adminFormAiCheckArchitecture,
                    value: v.aiArchitecture,
                    onChanged: enabled
                        ? (b) => _changed(aiArchitecture: b)
                        : null,
                  ),
                  AdminCheckbox(
                    label: l.adminFormAiCheckObjectsText,
                    value: v.aiObjectsText,
                    onChanged: enabled
                        ? (b) => _changed(aiObjectsText: b)
                        : null,
                  ),
                  if (checksIssue != null)
                    Text(
                      checksIssue,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.danger,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _hintsCard(
    AppLocalizations l,
    ImageFormState form,
    String? Function(ImageFormField, [List<AnswerPart>]) issue,
    bool enabled,
  ) {
    final hintsIssue = issue(ImageFormField.hints);
    Widget card(int i) {
      final c = _hintCtrls[i];
      Widget input(int k, String label) => AdminFormField(
        label: label,
        child: AdminTextInput(
          controller: c[k],
          semanticLabel: '${l.adminFormHintCard(i + 1)} – $label',
          enabled: enabled,
          hasError: hintsIssue != null,
          onChanged: (_) => _changed(),
        ),
      );
      Widget area(int k, String label) => AdminFormField(
        label: label,
        child: AdminTextArea(
          controller: c[k],
          semanticLabel: '${l.adminFormHintCard(i + 1)} – $label',
          enabled: enabled,
          hasError: hintsIssue != null,
          minLines: 2,
          maxLines: 6,
          onChanged: (_) => _changed(),
        ),
      );
      return Container(
        padding: const EdgeInsets.all(AppSpacing.s12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.adminFormHintCard(i + 1),
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.s10),
            input(0, l.adminFormHintTitleTr),
            const SizedBox(height: AppSpacing.s10),
            area(2, l.adminFormHintBodyTr),
            const SizedBox(height: AppSpacing.s10),
            input(1, l.adminFormHintTitleEn),
            const SizedBox(height: AppSpacing.s10),
            area(3, l.adminFormHintBodyEn),
          ],
        ),
      );
    }

    return AdminSectionCard(
      title: l.adminFormSectionHints,
      description: l.adminFormHintsNote,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = AppSpacing.s10;
              final three = constraints.maxWidth >= 560;
              final w = three
                  ? (constraints.maxWidth - 2 * gap) / 3
                  : constraints.maxWidth;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < hintSlots; i++)
                    SizedBox(width: w, child: card(i)),
                ],
              );
            },
          ),
          if (hintsIssue != null) ...[
            const SizedBox(height: AppSpacing.s10),
            Semantics(
              liveRegion: true,
              child: Text(
                hintsIssue,
                style: AppTextStyles.caption.copyWith(color: AppColors.danger),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _storyCard(
    AppLocalizations l,
    ImageFormState form,
    String? Function(ImageFormField, [List<AnswerPart>]) issue,
    bool enabled,
  ) {
    final storyIssue = issue(ImageFormField.story);
    final urlIssue = issue(ImageFormField.storyUrl);
    return AdminSectionCard(
      title: l.adminFormSectionStory,
      description: l.adminFormStoryNote,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminFormField(
            label: l.adminFormFieldStoryTr,
            error: storyIssue,
            child: AdminTextArea(
              controller: _storyTr,
              semanticLabel: l.adminFormFieldStoryTr,
              enabled: enabled,
              hasError: storyIssue != null,
              minLines: 4,
              maxLines: 12,
              onChanged: (_) => _changed(),
            ),
          ),
          const SizedBox(height: AppSpacing.s14),
          AdminFormField(
            label: l.adminFormFieldStoryEn,
            child: AdminTextArea(
              controller: _storyEn,
              semanticLabel: l.adminFormFieldStoryEn,
              enabled: enabled,
              hasError: storyIssue != null,
              minLines: 4,
              maxLines: 12,
              onChanged: (_) => _changed(),
            ),
          ),
          const SizedBox(height: AppSpacing.s14),
          AdminFormField(
            label: l.adminFormFieldStoryUrl,
            error: urlIssue,
            child: AdminTextInput(
              controller: _storyUrl,
              semanticLabel: l.adminFormFieldStoryUrl,
              enabled: enabled,
              hasError: urlIssue != null,
              keyboardType: TextInputType.url,
              onChanged: (_) => _changed(),
            ),
          ),
        ],
      ),
    );
  }

  List<String> get _currentTags =>
      ref.read(imageFormControllerProvider(widget.imageId)).values.tags;

  void _addTag() {
    final tags = _currentTags;
    final slug = slugifyTag(_tagInput.text);
    final problem = tagProblem(slug, tags);
    if (problem != null) {
      setState(() => _tagProblem = problem);
      return;
    }
    _tagInput.clear();
    setState(() => _tagProblem = null);
    _changed(tags: [...tags, slug!]);
  }

  void _removeTag(String tag) {
    _changed(
      tags: [
        for (final t in _currentTags)
          if (t != tag) t,
      ],
    );
  }

  Widget _tagsCard(
    AppLocalizations l,
    ImageFormState form,
    String? Function(ImageFormField, [List<AnswerPart>]) issue,
    bool enabled,
  ) {
    final tags = form.values.tags;
    final tagsIssue =
        issue(ImageFormField.tags) ??
        (_tagProblem == null ? null : l.adminTagProblemText(_tagProblem!));
    final full = tags.length >= tagsMax;
    return AdminSectionCard(
      title: l.adminFormSectionTags,
      description: l.adminFormTagsNote,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AdminFormField(
                  label: l.adminFormFieldTag,
                  error: tagsIssue,
                  child: AdminTextInput(
                    controller: _tagInput,
                    semanticLabel: l.adminFormFieldTag,
                    enabled: enabled && !full,
                    hasError: tagsIssue != null,
                    maxLength: 64,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_tagProblem != null) {
                        setState(() => _tagProblem = null);
                      }
                    },
                    onSubmitted: (_) => _addTag(),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s10),
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s20),
                child: AppButton(
                  label: l.adminFormTagAdd,
                  variant: AppButtonVariant.tonal,
                  onPressed: enabled && !full ? _addTag : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          Wrap(
            spacing: AppSpacing.s8,
            runSpacing: AppSpacing.s8,
            children: [
              for (final t in tags)
                AdminTagChip(
                  tag: t,
                  removeLabel: l.adminFormTagRemove(t),
                  onRemove: enabled ? () => _removeTag(t) : null,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            l.adminFormTagsCount(tags.length),
            style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  // --- location -----------------------------------------------------------

  /// The pin the fields describe; a half typed or invalid value keeps the
  /// last good pin on the map instead of breaking it.
  GeoPoint? _currentPin(ImageFormValues v) {
    final p = pinOf(v);
    if (p != null) {
      _lastPin = p;
    } else if (v.lat.trim().isEmpty && v.lng.trim().isEmpty) {
      _lastPin = null;
    }
    return _lastPin;
  }

  /// Opening camera (see [_frozenBounds]).
  MapBounds? _openingBounds(
    ImageFormState form,
    GeoPoint? pin,
    double? radiusKm,
  ) {
    final frozen = _frozenBounds;
    if (frozen != null) return frozen;
    final region = boundsForRegion(form.values.regionId);
    if (pin == null) return region;
    final stored =
        form.detail?.answer != null &&
        form.values.lat == form.baseline.lat &&
        form.values.lng == form.baseline.lng;
    final bounds = stored ? _aroundPin(pin, radiusKm) : region;
    _frozenBounds = bounds;
    return bounds;
  }

  static MapBounds _aroundPin(GeoPoint pin, double? radiusKm) {
    // About three radii on each side, at least ~5 km, at most 20 degrees.
    final d = ((radiusKm ?? 5) * 3 / 111).clamp(0.05, 20.0);
    return MapBounds(
      south: (pin.lat - d).clamp(-90.0, 90.0),
      north: (pin.lat + d).clamp(-90.0, 90.0),
      west: (pin.lng - d * 1.5).clamp(-180.0, 180.0),
      east: (pin.lng + d * 1.5).clamp(-180.0, 180.0),
    );
  }

  List<GeoPoint>? _ringFor(GeoPoint? pin, double? radiusKm) {
    if (pin == null || radiusKm == null || radiusKm <= 0 || radiusKm > 5000) {
      _ringCenter = null;
      _ringRadius = null;
      return _ring = null;
    }
    if (_ring == null || _ringCenter != pin || _ringRadius != radiusKm) {
      _ringCenter = pin;
      _ringRadius = radiusKm;
      _ring = geoCirclePolygon(pin, radiusKm);
    }
    return _ring;
  }

  /// A click on the map (or Enter on it): the fields take the point.
  void _dropPin(GeoPoint p) {
    final lng = ((p.lng + 540) % 360) - 180;
    _lat.text = formatCoordinateInput(p.lat.clamp(-90.0, 90.0));
    _lng.text = formatCoordinateInput(lng);
    _changed();
  }

  void _setRadius(double km) {
    _radius.text = formatNumber(km);
    _changed();
  }

  Widget _locationCard(
    AppLocalizations l,
    ImageFormState form,
    String? Function(ImageFormField, [List<AnswerPart>]) issue,
    GeoPoint? pin,
    double? radiusKm,
    bool locked,
    bool enabled,
  ) {
    final fieldsOn = enabled && !locked;
    final config = GuessMapConfig(
      initialBounds: _openingBounds(form, pin, radiusKm),
      ringStyle: const GuessRingStyle(
        fillOpacity: AppOpacity.adminRingFill,
        lineWidth: AppSizes.adminRingLineWidth,
      ),
      overlay: GuessMapOverlay(
        guess: pin,
        acceptanceRing: _ringFor(pin, radiusKm),
      ),
      tapEnabled: fieldsOn,
      languageCode: Localizations.localeOf(context).languageCode,
      onTap: (p) {
        if (fieldsOn) _dropPin(p);
      },
    );
    final latIssue = issue(ImageFormField.latitude, const [
      AnswerPart.latitude,
    ]);
    final lngIssue = issue(ImageFormField.longitude, const [
      AnswerPart.longitude,
    ]);
    final radiusIssue = issue(ImageFormField.radius, const [AnswerPart.radius]);
    final labelsIssue = issue(ImageFormField.locationLabels, const [
      AnswerPart.locationLabelTr,
      AnswerPart.locationLabelEn,
    ]);
    final titlesIssue = issue(ImageFormField.resultTitles, const [
      AnswerPart.resultTitleTr,
      AnswerPart.resultTitleEn,
    ]);
    Widget decimal(TextEditingController c, String label, String? error) =>
        AdminFormField(
          label: label,
          error: error,
          child: AdminTextInput(
            controller: c,
            semanticLabel: label,
            enabled: fieldsOn,
            hasError: error != null,
            keyboardType: const TextInputType.numberWithOptions(
              signed: true,
              decimal: true,
            ),
            inputFormatters: [_decimalFormatter],
            onChanged: (_) => _changed(),
          ),
        );
    Widget text(
      TextEditingController c,
      String label, {
      String? help,
      String? error,
    }) => AdminFormField(
      label: label,
      help: help,
      error: error,
      child: AdminTextInput(
        controller: c,
        semanticLabel: label,
        enabled: enabled,
        hasError: error != null,
        maxLength: 200,
        onChanged: (_) => _changed(),
      ),
    );
    final wl = l.whereLabels;
    return AdminSectionCard(
      title: l.adminFormSectionLocation,
      description: l.adminFormLocationDescription,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminLocationEditor(
            config: config,
            mapBuilder: ref.read(guessMapBuilderProvider),
            mapController: _mapController,
            mapSemanticLabel: l.adminFormMapLabel,
            mapSemanticValue: pin == null
                ? l.whereNoPin
                : formatCoordinate(pin, wl.coordinates),
            mapSemanticHint: l.whereMapSemanticHint,
            zoomInLabel: l.whereZoomIn,
            zoomOutLabel: l.whereZoomOut,
            mapLoadLabels: l.whereLabels.mapLoad,
            mapInteractive: fieldsOn,
            onDropAtCenter: _dropPin,
            latitudeField: decimal(_lat, l.adminFormFieldLat, latIssue),
            longitudeField: decimal(_lng, l.adminFormFieldLng, lngIssue),
            radiusTitle: l.adminFormRadiusTitle(
              radiusKm == null ? '–' : formatNumber(radiusKm),
            ),
            radiusSemanticLabel: l.adminFormRadiusSlider,
            radiusKm: radiusKm,
            onRadiusChanged: fieldsOn ? _setRadius : null,
            radiusField: decimal(_radius, l.adminFormFieldRadius, radiusIssue),
            help: l.adminFormRadiusHelp,
          ),
          const SizedBox(height: AppSpacing.s20),
          Semantics(
            header: true,
            child: Text(
              l.adminFormShownTexts,
              style: AppTextStyles.adminFieldLabel,
            ),
          ),
          const SizedBox(height: AppSpacing.s10),
          AdminFieldGrid(
            children: [
              text(
                _locationLabelTr,
                l.adminFormFieldLocationLabelTr,
                help: l.adminFormFieldLocationLabelHelp,
                error: labelsIssue,
              ),
              text(_locationLabelEn, l.adminFormFieldLocationLabelEn),
              text(
                _resultTitleTr,
                l.adminFormFieldResultTitleTr,
                help: l.adminFormFieldResultTitleHelp,
                error: titlesIssue,
              ),
              text(_resultTitleEn, l.adminFormFieldResultTitleEn),
            ],
          ),
        ],
      ),
    );
  }

  /// Digits, a minus (also U+2212), a point or a comma.
  static final TextInputFormatter _decimalFormatter =
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-−]'));

  static const String _otherLicense = '\u0000other';

  void _chooseLicense(String? choice) {
    if (choice == null) return;
    if (choice == _otherLicense) {
      setState(() => _licenseIsOther = true);
      _changed(license: _licenseOther.text);
    } else {
      setState(() => _licenseIsOther = false);
      _changed(license: choice);
    }
  }

  /// Digits with an optional leading minus (also U+2212, turned into "-").
  static final TextInputFormatter _yearFormatter =
      TextInputFormatter.withFunction((old, value) {
        final text = value.text.replaceAll('−', '-');
        if (!RegExp(r'^-?\d{0,5}$').hasMatch(text)) return old;
        return value.copyWith(text: text);
      });
}

const Object _keepValue = Object();

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

class _FormSkeleton extends StatelessWidget {
  const _FormSkeleton();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: AppSizes.adminTableSkeletonHeight,
    child: ClipRRect(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
      child: SkeletonBox(),
    ),
  );
}
