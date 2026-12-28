import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../room/room_code.dart';
import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_spacing.dart';
import 'app_button.dart';
import 'focus_ring_ground.dart';

/// "Have a code?" (A13.5): six boxes over ONE real text field, so pasting,
/// deleting and screen readers work as everywhere else. Small letters,
/// spaces and dashes are fine, a pasted link gives its code. Enter or the
/// button hands a complete code to [onSubmit]; nothing is sent by itself.
///
/// For a navy ground ([onLight] false) or a white page.
class RoomCodeForm extends StatefulWidget {
  const RoomCodeForm({
    super.key,
    required this.hint,
    required this.rejectedText,
    required this.fieldLabel,
    required this.actionLabel,
    required this.onSubmit,
    this.title,
    this.phone = false,
    this.onLight = false,
  });

  final String? title;
  final String hint;

  /// Shown instead of [hint] after a character no code contains.
  final String rejectedText;
  final String fieldLabel;
  final String actionLabel;
  final ValueChanged<String> onSubmit;
  final bool phone;
  final bool onLight;

  @override
  State<RoomCodeForm> createState() => _RoomCodeFormState();
}

class _RoomCodeFormState extends State<RoomCodeForm> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'room-code');
  bool _rejected = false;

  /// The button was pressed too early: the hint is what is missing.
  bool _incomplete = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  TextEditingValue _format(TextEditingValue old, TextEditingValue next) {
    final typed = readRoomCode(next.text);
    _rejected = typed.rejected;
    _incomplete = false;
    return TextEditingValue(
      text: typed.code,
      selection: TextSelection.collapsed(offset: typed.code.length),
    );
  }

  void _submit() {
    if (_text.text.length == roomCodeLength) {
      widget.onSubmit(_text.text);
    } else {
      setState(() => _incomplete = true);
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = widget.phone;
    final light = widget.onLight;
    final title = widget.title;
    final alert = _rejected || _incomplete;
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) ...[
          Semantics(
            header: true,
            child: Text(
              title,
              style: AppPageText.display(
                phone ? 32 : 34,
                color: light ? AppColors.textPrimary : AppColors.onDock,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
        ],
        Semantics(
          liveRegion: alert,
          child: Text(
            _rejected ? widget.rejectedText : widget.hint,
            key: const ValueKey('room-code-hint'),
            style: AppPageText.body(
              phone ? 15 : 16,
              weight: alert ? FontWeight.w700 : FontWeight.w500,
              color: light
                  ? (alert ? AppColors.danger : AppColors.textSecondary)
                  : (alert ? AppColors.accent : AppColors.roundDone),
            ),
          ),
        ),
        SizedBox(height: phone ? AppSpacing.s10 : AppSpacing.s12),
        _boxes(phone),
        SizedBox(height: phone ? AppSpacing.s12 : AppSpacing.s14),
        AppButton(
          key: const ValueKey('room-enter'),
          label: widget.actionLabel,
          variant: light ? AppButtonVariant.primary : AppButtonVariant.surface,
          size: AppButtonSize.page,
          height: phone ? AppRoomSizes.enterPhone : AppRoomSizes.enter,
          fontSize: phone ? 27 : 28,
          fullWidth: true,
          onPressed: _submit,
        ),
      ],
    );
    return light ? form : FocusRingGround(child: form);
  }

  Widget _boxes(bool phone) {
    final height = phone ? AppRoomSizes.codeBoxPhone : AppRoomSizes.codeBox;
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: ValueListenableBuilder(
                valueListenable: _text,
                builder: (context, value, _) => Row(
                  children: [
                    for (var i = 0; i < roomCodeLength; i++) ...[
                      if (i > 0) const SizedBox(width: AppRoomSizes.codeGap),
                      Expanded(child: _box(value.text, i, height, phone)),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // The field itself draws nothing: the boxes show its text.
          Positioned.fill(
            child: Semantics(
              label: widget.fieldLabel,
              child: TextSelectionTheme(
                data: const TextSelectionThemeData(
                  selectionColor: Colors.transparent,
                  selectionHandleColor: Colors.transparent,
                ),
                child: TextField(
                  key: const ValueKey('room-code-field'),
                  controller: _text,
                  focusNode: _focus,
                  expands: true,
                  maxLines: null,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.go,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  showCursor: false,
                  style: const TextStyle(color: Colors.transparent),
                  decoration: const InputDecoration.collapsed(hintText: null),
                  inputFormatters: [TextInputFormatter.withFunction(_format)],
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(String code, int i, double height, bool phone) {
    final filled = i < code.length;
    final current =
        _focus.hasFocus &&
        (i == code.length || i == roomCodeLength - 1 && code.length > i);
    final onLight = widget.onLight;
    return Container(
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled && !onLight ? AppColors.flap : AppColors.dockRaised,
        borderRadius: BorderRadius.circular(AppRadius.input),
        border: current
            ? Border.all(
                width: AppPageSizes.outlineWidth,
                color: onLight ? AppColors.accent : AppColors.roundDone,
              )
            : null,
      ),
      child: filled
          ? Text(
              code[i],
              textScaler: TextScaler.noScaling,
              style: AppPageText.display(
                phone ? AppRoomSizes.codeTextPhone : AppRoomSizes.codeText,
                height: 1,
                color: onLight ? AppColors.onDock : AppColors.flapText,
              ),
            )
          : current
          ? SizedBox(
              width: AppRoomSizes.codeCursorWidth,
              height: height * AppRoomSizes.codeCursorShare,
              child: const ColoredBox(color: AppColors.onDock),
            )
          : null,
    );
  }
}
