import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../l10n/app_localizations.dart';
import '../navigation/open_home.dart';
import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'auth_header_action.dart';
import 'brand_logo.dart';
import 'film_frame.dart';
import 'focus_ring_ground.dart';
import 'nav_link.dart';

/// true = the page uses its phone layout (A12.4b).
bool isPhonePage(BuildContext context) =>
    MediaQuery.sizeOf(context).width < AppPageSizes.wideBreakpoint;

/// Which destination of [FilmHeader] is the current page.
///
/// [room] (A13.5) also draws "With friends" as the current page; no other
/// page shows that entry until rooms are public (A13.12).
enum FilmNav { play, daily, profile, none, room }

/// Dark top bar of the A12.4b pages: PastPin (the static home page), "Play",
/// "Daily" and the account control on film, with a row of film holes below.
class FilmHeader extends ConsumerWidget {
  const FilmHeader({super.key, required this.current, this.holes = true});

  final FilmNav current;

  /// false: the page draws its own film strip under the bar.
  final bool holes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final phone = isPhonePage(context);
    final pad = MediaQuery.paddingOf(context);
    NavLink link(String label, FilmNav nav, String route) => NavLink(
      label: label,
      active: current == nav,
      onDark: true,
      dense: phone,
      onTap: current == nav ? () {} : () => context.go(route),
    );
    return ColoredBox(
      color: AppColors.film,
      child: FocusRingGround(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: pad.top),
            PageFrame(
              child: SizedBox(
                height: phone
                    ? AppPageSizes.headerHeightPhone
                    : AppPageSizes.headerHeight,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    BrandLogo(
                      size: phone ? AppPageSizes.logoPhone : AppPageSizes.logo,
                      color: AppColors.onDock,
                      onTap: ref.read(openHomeProvider),
                    ),
                    if (phone && current == FilmNav.room) ...[
                      const SizedBox(width: AppSpacing.s12),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            l.roomNav,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppPageText.display(
                              AppPageSizes.headerTitlePhone,
                              color: AppColors.roundDone,
                            ),
                          ),
                        ),
                      ),
                    ],
                    // Shrinks instead of running out of the bar (large
                    // system text on a narrow phone).
                    Flexible(
                      fit: phone && current == FilmNav.room
                          ? FlexFit.tight
                          : FlexFit.loose,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!phone || current != FilmNav.room) ...[
                              link(l.playNavPlay, FilmNav.play, AppRoutes.play),
                              if (current == FilmNav.room)
                                link(l.roomNav, FilmNav.room, AppRoutes.rooms),
                              link(
                                l.playNavDaily,
                                FilmNav.daily,
                                AppRoutes.daily,
                              ),
                            ],
                            SizedBox(
                              width: phone ? AppSpacing.s8 : AppSpacing.s14,
                            ),
                            AuthHeaderAction(
                              active: current == FilmNav.profile,
                              onDark: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (holes) const FilmHoles(),
          ],
        ),
      ),
    );
  }
}

/// One row of film holes across the whole width. Decorative only.
class FilmHoles extends StatelessWidget {
  const FilmHoles({super.key, this.height = AppPageSizes.holesHeight});

  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: const CustomPaint(painter: _HoleRowPainter()),
      ),
    ),
  );
}

class _HoleRowPainter extends CustomPainter {
  const _HoleRowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.background;
    final top = (size.height - AppSizes.filmHoleHeight) / 2;
    // Half a gap at both ends, like a strip that runs on past the window.
    const inset = (AppSizes.filmHolePitch - AppSizes.filmHoleWidth) / 2;
    for (final x in filmHolePositions(size.width - 2 * inset)) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            inset + x,
            top,
            AppSizes.filmHoleWidth,
            AppSizes.filmHoleHeight,
          ),
          const Radius.circular(AppRadius.flapSmall),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HoleRowPainter oldDelegate) => false;
}

/// Page content width (A12.4b): the window minus the side margins, at most
/// [AppPageSizes.maxWidth], centred.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.child,
    this.vertical = 0,
    this.top,
    this.bottom,
  });

  final Widget child;

  /// Room above and below; [top] and [bottom] override one side.
  final double vertical;
  final double? top;
  final double? bottom;

  @override
  Widget build(BuildContext context) {
    final phone = isPhonePage(context);
    final pad = MediaQuery.paddingOf(context);
    final side = phone ? AppPageSizes.sidePhone : AppPageSizes.sideDesktop;
    // Margins instead of a centred box: the child keeps the height it is
    // given (pages spread extra height into their cards).
    final room = MediaQuery.sizeOf(context).width - pad.horizontal;
    final margin = math.max(side, (room - AppPageSizes.maxWidth) / 2);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        margin + pad.left,
        top ?? vertical,
        margin + pad.right,
        bottom ?? vertical,
      ),
      child: child,
    );
  }
}

/// Page of A12.4b: [FilmHeader], then [body] at least as high as the rest of
/// the window ([body] may use [Expanded] to spread extra height); it scrolls
/// only when it needs more. [bottom] stays fixed under it.
class FilmPage extends StatelessWidget {
  const FilmPage({
    super.key,
    required this.current,
    required this.body,
    this.holes = true,
    this.color = AppColors.background,
    this.bottom,
  });

  final FilmNav current;
  final Widget body;
  final bool holes;
  final Color color;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: color,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilmHeader(current: current, holes: holes),
        Expanded(child: FillOrScroll(child: body)),
        ?bottom,
      ],
    ),
  );
}

/// Gives [child] the whole viewport height, or its own height with
/// scrolling when that is more. [child] must support intrinsic heights.
class FillOrScroll extends StatelessWidget {
  const FillOrScroll({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [SliverFillRemaining(hasScrollBody: false, child: child)],
  );
}
