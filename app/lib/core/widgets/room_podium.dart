import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_spacing.dart';
import 'avatar_image.dart';

/// Somebody on the podium.
class RoomPodiumPlace {
  const RoomPodiumPlace({
    required this.seat,
    required this.rank,
    required this.label,
    required this.avatarId,
    required this.total,
    required this.semanticLabel,
    this.title,
    this.why,
    this.gone,
  });

  final int seat;

  /// Decides height and colour: equal ranks stand equally high.
  final int rank;

  /// "2. Eren".
  final String label;
  final int avatarId;
  final String total;

  /// "Time Traveller" and what it is for.
  final String? title;
  final String? why;

  /// "Left", instead of a title; the picture is faded.
  final String? gone;
  final String semanticLabel;
}

/// Measures of a rank on the podium.
typedef _Step = ({
  double block,
  double avatar,
  double name,
  double score,
  Color color,
});

/// The first three (A13.6, designs Bitis and TBitis), in the order they
/// stand: second, first, third; fewer people make a narrower group in the
/// middle. Drawn for one height and scaled to the room it gets.
class RoomPodium extends StatelessWidget {
  const RoomPodium({super.key, required this.places, this.phone = false});

  final List<RoomPodiumPlace> places;
  final bool phone;

  static const _desktop = <_Step>[
    (block: 212, avatar: 300, name: 50, score: 41, color: AppColors.accent),
    (block: 184, avatar: 290, name: 42, score: 34, color: AppColors.surface),
    (block: 164, avatar: 272, name: 42, score: 34, color: AppColors.roundDone),
  ];
  static const _phone = <_Step>[
    (block: 140, avatar: 226, name: 27, score: 22, color: AppColors.accent),
    (block: 108, avatar: 196, name: 23, score: 19, color: AppColors.surface),
    (block: 92, avatar: 184, name: 23, score: 19, color: AppColors.roundDone),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = math.min(
        AppRoomSizes.podiumMaxScale,
        box.maxHeight /
            (phone
                ? AppRoomSizes.podiumHeightPhone
                : AppRoomSizes.podiumHeight),
      );
      final gap = phone ? AppRoomSizes.podiumGapPhone : AppRoomSizes.podiumGap;
      final side = phone
          ? AppRoomSizes.podiumSidePhone
          : AppRoomSizes.podiumSide;
      final width = math.min(
        box.maxWidth - 2 * side,
        places.length * AppRoomSizes.podiumBlock * math.max(1, scale) +
            (places.length - 1) * gap,
      );
      return Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          width: math.max(0, width),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, p) in places.indexed) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  flex: p.rank == 1 ? 112 : 100,
                  child: _place(p, scale),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _place(RoomPodiumPlace p, double scale) {
    final step = (phone ? _phone : _desktop)[(p.rank - 1).clamp(0, 2)];
    // The block stays high enough for readable words; the figure gives way.
    final block = math.max(
      step.block * scale,
      phone ? AppRoomSizes.podiumBlockMinPhone[(p.rank - 1).clamp(0, 2)] : 0.0,
    );
    final avatar = math.max(0.0, (step.block + step.avatar) * scale - block);
    // Written in full size as long as the block has the height for it.
    final text = math.min(1.0, scale);
    return Semantics(
      key: ValueKey('podium-${p.seat}'),
      container: true,
      excludeSemantics: true,
      label: p.semanticLabel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: avatar,
            // Wider than its block on a phone: the arms may reach out.
            child: OverflowBox(
              maxWidth: avatar,
              minWidth: avatar,
              child: Opacity(
                opacity: p.gone == null ? 1 : AppRoomSizes.offlineOpacity,
                child: AvatarFullImage(avatarId: p.avatarId, size: avatar),
              ),
            ),
          ),
          Container(
            key: ValueKey('podium-block-${p.seat}'),
            height: block,
            padding: EdgeInsets.fromLTRB(
              phone ? AppSpacing.s6 : AppSpacing.s14,
              (phone ? AppSpacing.s4 : AppSpacing.s14) * text,
              phone ? AppSpacing.s6 : AppSpacing.s14,
              AppSpacing.s4 * text,
            ),
            decoration: BoxDecoration(
              color: step.color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.card),
              ),
            ),
            child: Column(
              children: [
                _name(
                  p.label,
                  math.max(AppRoomSizes.podiumNameMin, step.name * text),
                ),
                _line(
                  p.total,
                  AppPageText.display(
                    math.max(AppRoomSizes.podiumScoreMin, step.score * text),
                  ),
                ),
                SizedBox(height: AppSpacing.s4 * text),
                if (p.gone case final gone?)
                  Flexible(
                    child: _line(
                      gone,
                      AppPageText.body(
                        phone ? 14 : 16,
                        weight: FontWeight.w600,
                      ),
                    ),
                  )
                else if (p.title case final title?)
                  Flexible(child: _chip(title)),
                if (!phone && scale >= 0.9)
                  if (p.why case final why?) ...[
                    const SizedBox(height: AppSpacing.s8),
                    _line(
                      why,
                      AppPageText.body(
                        15,
                        weight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(String text, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, style: style),
  );

  /// Smaller when it does not fit, down to a readable size, then cut.
  Widget _name(String label, double size) => LayoutBuilder(
    builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: AppPageText.display(size)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final fits = painter.width <= box.maxWidth
          ? size
          : math.max(
              math.min(size, AppRoomSizes.podiumNameMin),
              size * box.maxWidth / painter.width * 0.98,
            );
      painter.dispose();
      return Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: AppPageText.display(fits),
      );
    },
  );

  Widget _chip(String title) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Container(
      padding: EdgeInsets.symmetric(
        horizontal: phone ? AppSpacing.s8 : AppSpacing.s12,
        vertical: AppSpacing.s6,
      ),
      decoration: BoxDecoration(
        color: AppColors.textPrimary,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Text(
        title,
        maxLines: 1,
        style: AppPageText.body(
          phone ? 13 : 16,
          weight: FontWeight.w700,
          height: 1.2,
          color: AppColors.onDock,
        ),
      ),
    ),
  );
}
