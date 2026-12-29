import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'avatar_image.dart';

/// One line of [RoomRankingList], texts ready to be drawn.
class RoomRankingEntry {
  const RoomRankingEntry({
    required this.seat,
    required this.rank,
    required this.name,
    required this.avatarId,
    required this.note,
    required this.moved,
    required this.gained,
    required this.total,
    required this.isMe,
    required this.faded,
    required this.semanticLabel,
  });

  final int seat;
  final int rank;
  final String name;
  final int avatarId;

  /// Under the name: "517 km", "No guess", "Left".
  final String? note;

  /// Places won (+) or lost (−); null = no earlier round.
  final int? moved;

  /// "+6.880".
  final String gained;
  final String total;
  final bool isMe;
  final bool faded;
  final String semanticLabel;
}

/// The ranking after a round (A13.6, designs Sonuc and TSonuc): rows of
/// [rowHeight]; when they need more than the given height they scroll and my
/// own row is brought into view.
class RoomRankingList extends StatefulWidget {
  const RoomRankingList({
    super.key,
    required this.entries,
    required this.rowHeight,
    this.phone = false,
  });

  final List<RoomRankingEntry> entries;
  final double rowHeight;
  final bool phone;

  @override
  State<RoomRankingList> createState() => _RoomRankingListState();
}

class _RoomRankingListState extends State<RoomRankingList> {
  final ScrollController _scroll = ScrollController();
  Object? _shownFor;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showMe(double height) {
    final mine = widget.entries.indexWhere((e) => e.isMe);
    final key = (mine, widget.rowHeight, height);
    if (mine < 0 || key == _shownFor) return;
    _shownFor = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final p = _scroll.position;
      _scroll.jumpTo(
        ((mine + 0.5) * widget.rowHeight - height / 2).clamp(
          0.0,
          p.maxScrollExtent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _showMe(box.maxHeight);
      return Scrollbar(
        controller: _scroll,
        child: ListView.builder(
          key: const ValueKey('room-ranking'),
          controller: _scroll,
          padding: EdgeInsets.zero,
          itemExtent: widget.rowHeight,
          itemCount: widget.entries.length,
          itemBuilder: (context, i) => _Row(
            entry: widget.entries[i],
            line:
                i > 0 && !widget.entries[i].isMe && !widget.entries[i - 1].isMe,
            phone: widget.phone,
          ),
        ),
      );
    },
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.line, required this.phone});

  final RoomRankingEntry entry;

  /// A hairline above.
  final bool line;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final me = e.isMe;
    Widget right(double width, Widget child) => SizedBox(
      width: width,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: child,
      ),
    );
    return Semantics(
      key: ValueKey('rank-row-${e.seat}'),
      container: true,
      excludeSemantics: true,
      label: e.semanticLabel,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: phone ? AppSpacing.s8 : AppSpacing.s10,
        ),
        decoration: BoxDecoration(
          color: me ? AppColors.accent : null,
          borderRadius: me ? BorderRadius.circular(AppRadius.small) : null,
          border: line
              ? const Border(
                  top: BorderSide(
                    width: AppSizes.borderWidth,
                    color: AppColors.border,
                  ),
                )
              : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: phone
                  ? AppRoomSizes.rankNumberPhone
                  : AppRoomSizes.rankNumber,
              child: Text(
                '${e.rank}',
                maxLines: 1,
                style: AppPageText.display(phone ? 21 : 25),
              ),
            ),
            Opacity(
              opacity: e.faded ? AppRoomSizes.offlineOpacity : 1,
              child: AvatarImage(
                avatarId: e.avatarId,
                size: phone
                    ? AppRoomSizes.rankAvatarPhone
                    : AppRoomSizes.rankAvatar,
                ground: AppColors.roundDone,
              ),
            ),
            SizedBox(width: phone ? AppSpacing.s8 : AppSpacing.s10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppPageText.body(
                      phone ? 16 : 17,
                      weight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                  if (e.note case final n?)
                    Text(
                      n,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppPageText.body(
                        13,
                        weight: FontWeight.w500,
                        height: 1.15,
                        color: me
                            ? AppColors.onAccent
                            : AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              width: phone ? AppRoomSizes.rankMovePhone : AppRoomSizes.rankMove,
              child: _Moved(moved: e.moved, me: me, phone: phone),
            ),
            right(
              phone ? AppRoomSizes.rankGainPhone : AppRoomSizes.rankGain,
              Text(
                e.gained,
                style: AppPageText.body(
                  phone ? 14 : 15,
                  weight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            SizedBox(width: phone ? AppSpacing.s6 : AppSpacing.s8),
            right(
              phone ? AppRoomSizes.rankTotalPhone : AppRoomSizes.rankTotal,
              Text(e.total, style: AppPageText.display(phone ? 22 : 25)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Up, down or "–". On the yellow row only the arrow has the colour: the
/// number would be too weak there.
class _Moved extends StatelessWidget {
  const _Moved({required this.moved, required this.me, required this.phone});

  final int? moved;
  final bool me;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final m = moved ?? 0;
    final color = m > 0 ? AppColors.success : AppColors.danger;
    final style = AppPageText.body(
      phone ? 14 : 15,
      weight: FontWeight.w700,
      height: 1.1,
      color: me
          ? AppColors.onAccent
          : m == 0
          ? AppColors.textSecondary
          : color,
    );
    if (m == 0) return Text('–', style: style);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Icon(
            m > 0 ? LucideIcons.chevronUp : LucideIcons.chevronDown,
            size: AppSizes.icon16,
            color: color,
          ),
          Text('${m.abs()}', style: style),
        ],
      ),
    );
  }
}

/// A line of the finish page's list: a place of the ranking, or a round.
class RoomFinishEntry {
  const RoomFinishEntry({
    required this.id,
    required this.number,
    required this.title,
    required this.value,
    required this.semanticLabel,
    this.note,
    this.avatarId,
    this.isMe = false,
    this.faded = false,
  });

  final String id;
  final int number;
  final String title;

  /// The title won, "Left", or who won the round.
  final String? note;
  final String value;
  final String semanticLabel;

  /// Null = no picture (a round).
  final int? avatarId;
  final bool isMe;
  final bool faded;
}

/// The list beside (phone: under) the podium. The rows share the given height
/// and scroll when they would get lower than [minRow].
class RoomFinishList extends StatefulWidget {
  const RoomFinishList({
    super.key,
    required this.entries,
    required this.minRow,
    this.phone = false,
  });

  final List<RoomFinishEntry> entries;
  final double minRow;
  final bool phone;

  @override
  State<RoomFinishList> createState() => _RoomFinishListState();
}

class _RoomFinishListState extends State<RoomFinishList> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = widget.entries.length;
      final each = n == 0 ? widget.minRow : box.maxHeight / n;
      return Scrollbar(
        controller: _scroll,
        child: ListView.builder(
          key: const ValueKey('room-finish-list'),
          controller: _scroll,
          padding: EdgeInsets.zero,
          itemExtent: each < widget.minRow ? widget.minRow : each,
          itemCount: n,
          itemBuilder: (context, i) => _row(widget.entries[i], i > 0),
        ),
      );
    },
  );

  Widget _row(RoomFinishEntry e, bool line) {
    final phone = widget.phone;
    final title = Text(
      e.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppPageText.body(
        phone ? 16 : 17,
        weight: FontWeight.w700,
        height: 1.2,
      ),
    );
    final note = e.note == null
        ? null
        : Text(
            e.note!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppPageText.body(
              14,
              weight: FontWeight.w600,
              height: 1.2,
              color: e.isMe ? AppColors.onAccent : AppColors.textSecondary,
            ),
          );
    return Semantics(
      key: ValueKey('finish-row-${e.id}'),
      container: true,
      excludeSemantics: true,
      label: e.semanticLabel,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
        decoration: BoxDecoration(
          color: e.isMe ? AppColors.accent : null,
          borderRadius: e.isMe ? BorderRadius.circular(AppRadius.small) : null,
          border: line && !e.isMe
              ? const Border(
                  top: BorderSide(
                    width: AppSizes.borderWidth,
                    color: AppColors.border,
                  ),
                )
              : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: phone
                  ? AppRoomSizes.rankNumberPhone
                  : AppRoomSizes.rankNumber,
              child: Text(
                '${e.number}',
                style: AppPageText.display(phone ? 21 : 25),
              ),
            ),
            if (e.avatarId case final a?) ...[
              Opacity(
                opacity: e.faded ? AppRoomSizes.offlineOpacity : 1,
                child: AvatarImage(
                  avatarId: a,
                  size: phone
                      ? AppRoomSizes.finishAvatarPhone
                      : AppRoomSizes.finishAvatar,
                  ground: AppColors.roundDone,
                ),
              ),
              const SizedBox(width: AppSpacing.s10),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, ?note],
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Text(e.value, style: AppPageText.display(phone ? 24 : 26)),
          ],
        ),
      ),
    );
  }
}
