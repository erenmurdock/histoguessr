import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/models/round_models.dart';
import '../../../core/providers.dart';
import '../../../core/storage/image_variant.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../core/widgets/photo_stage.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/zoomable_photo_labels_l10n.dart';
import '../../guess/guess_providers.dart';
import 'room_answer_text.dart';
import 'room_round_data.dart';

/// Small picture of a round's photo. Decorative: the text beside it names it.
class RoomThumb extends ConsumerWidget {
  const RoomThumb({
    super.key,
    required this.image,
    required this.width,
    required this.height,
  });

  final RoundImage image;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.small),
      child: SizedBox(
        width: width,
        height: height,
        child: ColoredBox(
          color: AppColors.dockRaised,
          child: Image(
            image: ref.watch(guessImageProviderProvider)(
              image.urlFor(
                ref.watch(imageUrlBuilderProvider),
                variant: ImageVariant.thumb,
              ),
            ),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    ),
  );
}

/// The size of a round's photo, if the server knows it.
Size? roomImageSize(RoundImage image) => image.width > 0 && image.height > 0
    ? Size(image.width.toDouble(), image.height.toDouble())
    : null;

PhotoStageLabels roomPhotoLabels(AppLocalizations l) => PhotoStageLabels(
  photo: l.zoomablePhotoLabels,
  fitAll: l.guessFitAll,
  fill: l.guessFitFill,
);

/// "Closest: Zeynep, 281 km" with the face, over the result map.
class RoomClosestBox extends StatelessWidget {
  const RoomClosestBox({
    super.key,
    required this.data,
    required this.maxWidth,
    this.phone = false,
  });

  final RoomResultData data;
  final double maxWidth;
  final bool phone;

  static TextStyle _style(bool phone) => AppPageText.display(
    phone ? 19 : 23,
    color: AppColors.onDock,
    height: 1.1,
  );
  static double _avatar(bool phone) =>
      phone ? AppRoomSizes.closestAvatarPhone : AppRoomSizes.closestAvatar;
  static double _height(bool phone) =>
      phone ? AppRoomSizes.closestPhone : AppRoomSizes.closest;

  /// Its size on the map, for keeping pins off it; null = not shown.
  static Size? sizeOf(
    RoomResultData data, {
    required double maxWidth,
    bool phone = false,
  }) {
    final text = data.closestText;
    if (text == null) return null;
    final width =
        roomTextWidth(text, _style(phone)) +
        2 * AppSpacing.s14 +
        (data.closest.isEmpty ? 0 : _avatar(phone) + AppSpacing.s8);
    return Size(width < maxWidth ? width : maxWidth, _height(phone));
  }

  @override
  Widget build(BuildContext context) {
    final text = data.closestText;
    if (text == null) return const SizedBox.shrink();
    final face = data.closest.firstOrNull;
    return IgnorePointer(
      child: Container(
        key: const ValueKey('room-closest'),
        height: _height(phone),
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
        decoration: BoxDecoration(
          color: AppColors.dock,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (face != null) ...[
              AvatarImage(
                avatarId: face.avatarId,
                size: _avatar(phone),
                ground: AppColors.roundDone,
              ),
              const SizedBox(width: AppSpacing.s8),
            ],
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _style(phone),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Berlin Wall · 1989" on navy: on one line as long as that is readable,
/// else on two smaller ones that do not tear the year off its dot.
class RoomAnswerLine extends StatelessWidget {
  const RoomAnswerLine({
    super.key,
    required this.answer,
    required this.large,
    required this.small,
  });

  /// Null = the answer is gone.
  final RoomAnswerText? answer;
  final double large;
  final double small;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final text = answer?.line ?? AppLocalizations.of(context).roomNoAnswer;
      TextStyle style(double size) =>
          AppPageText.display(size, color: AppColors.onDock);
      final oneLine =
          large * box.maxWidth / roomTextWidth(text, style(large)) >= small;
      return oneLine
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(text, maxLines: 1, style: style(large)),
            )
          : Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: style(small),
            );
    },
  );
}

/// "Right answer · Berlin"; only the place when both have no room.
class RoomAnswerEyebrow extends StatelessWidget {
  const RoomAnswerEyebrow({
    super.key,
    required this.answer,
    required this.style,
  });

  final RoomAnswerText answer;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final place = answer.place;
      final label = AppLocalizations.of(context).guessCorrectAnswer;
      final whole = [label, ?place].join(' · ');
      return Text(
        roomTextWidth(whole, style) <= box.maxWidth ? whole : place ?? label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        semanticsLabel: whole,
        style: style,
      );
    },
  );
}
