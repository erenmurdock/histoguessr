import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/profile/avatars.dart';
import '../../core/profile/my_profile_providers.dart';
import '../../core/profile/nickname.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_room_theme.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_confirm_dialog.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/room_code_input.dart';
import '../../core/widgets/room_identity_card.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/room_l10n.dart';
import 'room_identity_dialog.dart';
import 'room_identity_storage.dart';
import 'room_options.dart';
import 'room_setup.dart';
import 'room_state.dart';

/// `/oda` (A13.5, designs Giris and TGiris): set a room up, or enter one
/// with a code, and how a guest will look there.
class RoomEntryScreen extends ConsumerStatefulWidget {
  const RoomEntryScreen({super.key});

  @override
  ConsumerState<RoomEntryScreen> createState() => _RoomEntryScreenState();
}

class _RoomEntryScreenState extends ConsumerState<RoomEntryScreen> {
  RoomSetup _setup = const RoomSetup();
  bool _creating = false;
  GameError? _error;

  // How a guest looks: what was chosen, over what the server gave.
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  RoomIdentity? _identity;
  bool _nameTouched = false;
  bool _nameWrong = false;

  AppLocalizations get _l => AppLocalizations.of(context);
  Size get _window => MediaQuery.sizeOf(context);

  @override
  void initState() {
    super.initState();
    unawaited(_loadIdentity());
  }

  Future<void> _loadIdentity() async {
    final saved = await ref.read(roomIdentityStorageProvider).load();
    if (!mounted) return;
    setState(() {
      _identity = saved;
      final name = saved.name;
      if (name != null && !_nameTouched) _name.text = name;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  // ---- identity ---------------------------------------------------------------

  /// The own profile row; a guest has one too, with the automatic name.
  MyProfileLook _look() {
    final actor = ref.watch(profileActorProvider);
    final id = actor.userId;
    final row = id == null ? null : ref.watch(myProfileProvider(id)).value;
    return (
      guest: !actor.permanent,
      name: row?.displayName ?? '',
      avatarId: row?.avatarId ?? defaultAvatarId,
    );
  }

  void _keepIdentity({String? name, int? avatarId}) {
    final next = RoomIdentity(name: name, avatarId: avatarId);
    _identity = next;
    unawaited(ref.read(roomIdentityStorageProvider).save(next));
  }

  /// What is written; null = the automatic name stays.
  String? _chosenName(MyProfileLook own) {
    final name = cleanNickname(_name.text);
    return name.isEmpty || name == own.name ? null : name;
  }

  NicknameProblem? _nameProblem() =>
      cleanNickname(_name.text).isEmpty ? null : nicknameProblem(_name.text);

  void _onName(MyProfileLook own) {
    setState(() {
      _nameTouched = true;
      _nameWrong = false;
      if (_nameProblem() == null) {
        _keepIdentity(name: _chosenName(own), avatarId: _identity?.avatarId);
      }
    });
  }

  Future<void> _editLook(MyProfileLook own) async {
    if (!own.guest) {
      context.go(AppRoutes.profile);
      return;
    }
    await showDialog<bool>(
      context: context,
      builder: (_) => RoomIdentityDialog(
        name: _name.text,
        avatarId: _identity?.avatarId ?? own.avatarId,
        onSave: (name, avatarId) async {
          setState(() {
            _name.text = name;
            _nameTouched = true;
            _nameWrong = false;
            _keepIdentity(
              name: _chosenName(own),
              avatarId: avatarId == own.avatarId ? null : avatarId,
            );
          });
          return null;
        },
      ),
    );
  }

  /// A name that cannot be used would be dropped silently: say so instead.
  bool _nameReady(MyProfileLook own) {
    if (!own.guest || _nameProblem() == null) return true;
    setState(() => _nameWrong = true);
    if (isPhonePage(context)) {
      unawaited(_editLook(own));
    } else {
      _nameFocus.requestFocus();
    }
    return false;
  }

  // ---- into a room --------------------------------------------------------------

  void _enter(MyProfileLook own, String code) {
    if (_nameReady(own)) context.go(AppRoutes.room(code));
  }

  Future<void> _create(MyProfileLook own, {bool leaveCurrent = false}) async {
    if (_creating || !_nameReady(own)) return;
    setState(() {
      _creating = true;
      _error = null;
    });
    final settings = _setup.toSettings();
    try {
      final reply = await ref
          .read(roomApiProvider)
          .createRoom(
            filters: settings.filters,
            roundTimeLimitSeconds: settings.roundTimeLimitSeconds,
            leaveCurrent: leaveCurrent,
          );
      if (!mounted) return;
      switch (reply) {
        case RoomCreated(:final snapshot):
          // Stays busy: the page is left right away.
          context.go(AppRoutes.room(snapshot.code));
        case CreateInOtherRoom(:final code):
          setState(() => _creating = false);
          await _askSwitch(own, code);
      }
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = GameError.fromException(e);
      });
    }
  }

  Future<void> _askSwitch(MyProfileLook own, String code) async {
    final l = _l;
    final answer = await showDialog<bool>(
      context: context,
      builder: (_) => AppConfirmDialog(
        title: l.roomOtherTitle,
        body: l.roomOtherCreateBody(code),
        confirmLabel: l.roomCreateNew,
        otherLabel: l.roomOtherBack,
      ),
    );
    if (!mounted) return;
    if (answer == true) return _create(own, leaveCurrent: true);
    if (answer == false) context.go(AppRoutes.room(code));
  }

  // ---- layout ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final own = _look();
    if (own.guest &&
        !_nameTouched &&
        _identity != null &&
        _identity!.name == null &&
        _name.text != own.name) {
      _name.text = own.name;
    }
    return isPhonePage(context) ? _phone(own) : _wide(own);
  }

  Widget _phone(MyProfileLook own) {
    // One question less: its height goes between all the parts, not into one
    // gap above the button.
    final spread = watchOffered(ref)?.kinds().isEmpty ?? false;
    return FilmPage(
      current: FilmNav.room,
      color: AppColors.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: AppColors.dock,
            child: PageFrame(
              top: AppSpacing.s18,
              bottom: AppSpacing.s20,
              child: _codeForm(own, phone: true),
            ),
          ),
          Expanded(
            child: PageFrame(
              top: AppSpacing.s18,
              bottom: math.max(
                AppSpacing.s12,
                MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _title(phone: true),
                  const SizedBox(height: AppSpacing.s12),
                  if (spread) const Spacer(),
                  RoomOptions(
                    setup: _setup,
                    onChanged: _onSetup,
                    width: _window.width,
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  if (spread) const Spacer(),
                  RoomIdentityRow(
                    avatarId: _avatarOf(own),
                    name: own.guest ? _name.text : own.name,
                    nameLabel: own.guest
                        ? _l.roomNameLabel
                        : _l.roomFromProfile,
                    changeLabel: _l.roomChange,
                    onChange: () => _editLook(own),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  const Spacer(),
                  ..._createPart(own, phone: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _wide(MyProfileLook own) {
    final l = _l;
    final content = math.min(
      _window.width - 2 * AppPageSizes.sideDesktop,
      AppPageSizes.maxWidth,
    );
    final side = _window.width < AppRoomSizes.sideNarrowBelow
        ? AppRoomSizes.sideNarrow
        : AppRoomSizes.side;
    final problem = _nameProblem();
    return FilmPage(
      current: FilmNav.room,
      body: PageFrame(
        top: AppSpacing.s16,
        bottom: AppSpacing.s20,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.s26,
                  AppSpacing.s18,
                  AppSpacing.s26,
                  AppSpacing.s20,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _title(phone: false),
                    const SizedBox(height: AppSpacing.s12),
                    Expanded(
                      child: RoomOptions(
                        setup: _setup,
                        onChanged: _onSetup,
                        width: content - side - AppSpacing.s18,
                        fill: true,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s14),
                    ..._createPart(own, phone: false),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s18),
            SizedBox(
              width: side,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.s20,
                      horizontal: AppSpacing.s22,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.dock,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                    child: _codeForm(own, phone: false),
                  ),
                  const SizedBox(height: AppSpacing.s14),
                  Expanded(
                    child: RoomIdentityCard(
                      title: l.roomLookTitle,
                      tall: _window.height >= AppRoomSizes.tallFrom,
                      avatarId: _avatarOf(own),
                      name: own.name,
                      nameLabel: l.roomNameLabel,
                      note: l.roomFromProfile,
                      changeLabel: own.guest
                          ? l.roomChangeAvatar
                          : l.roomChange,
                      onChange: () => _editLook(own),
                      controller: own.guest ? _name : null,
                      focusNode: _nameFocus,
                      onNameChanged: (_) => _onName(own),
                      errorText: own.guest && _nameWrong && problem != null
                          ? l.roomNameProblem(problem)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _avatarOf(MyProfileLook own) =>
      own.guest ? _identity?.avatarId ?? own.avatarId : own.avatarId;

  void _onSetup(RoomSetup next) => setState(() {
    _setup = next;
    _error = null;
  });

  Widget _codeForm(MyProfileLook own, {required bool phone}) => RoomCodeForm(
    title: _l.roomCodeTitle,
    hint: _l.roomCodeHint,
    rejectedText: _l.roomCodeRejected,
    fieldLabel: _l.roomCodeField,
    actionLabel: _l.roomEnter,
    phone: phone,
    onSubmit: (code) => _enter(own, code),
  );

  Widget _title({required bool phone}) => Wrap(
    spacing: AppSpacing.s18,
    runSpacing: AppSpacing.s4,
    crossAxisAlignment: WrapCrossAlignment.end,
    children: [
      Semantics(
        header: true,
        child: Text(
          _l.roomCreateTitle,
          style: AppPageText.display(phone ? 32 : 46, height: 1),
        ),
      ),
      Text(
        _l.roomCreateSubtitle,
        style: AppPageText.body(
          phone ? 15 : 16,
          color: AppColors.textSecondary,
        ),
      ),
    ],
  );

  /// The button, above it why it is off or did not work.
  List<Widget> _createPart(MyProfileLook own, {required bool phone}) {
    final few = watchFewPhotos(ref, _setup);
    final error = _error;
    final problem = few
        ? _l.roomFewPhotos
        : error == null
        ? null
        : _l.messageFor(error);
    return [
      if (problem != null) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            problem,
            key: const ValueKey('create-problem'),
            style: AppPageText.body(
              16,
              weight: FontWeight.w600,
              color: AppColors.danger,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s10),
      ],
      AppButton(
        key: const ValueKey('room-create'),
        label: _creating ? _l.roomCreating : _l.roomCreate,
        size: AppButtonSize.page,
        height: phone ? AppRoomSizes.createPhone : AppRoomSizes.create,
        fontSize: phone ? 33 : 36,
        fullWidth: true,
        onPressed: few ? null : () => _create(own),
      ),
    ];
  }
}

/// How the visitor looks without choosing anything.
typedef MyProfileLook = ({bool guest, String name, int avatarId});
