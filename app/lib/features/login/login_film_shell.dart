import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/navigation/open_home.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/film_photo_strip.dart';
import '../../l10n/app_localizations.dart';

/// Shell of the login and the redirect pages (A12.4b, design 06): the film
/// with one photo on the left (on a phone a strip on top), the form on white.
/// [onClose] adds the close button.
class LoginFilmShell extends ConsumerWidget {
  const LoginFilmShell({
    super.key,
    required this.child,
    this.onClose,
    this.footer,
    this.filmTitle,
    this.filmText,
  });

  /// Under the photo; the sign-in texts by default.
  final String? filmTitle;
  final String? filmText;

  final Widget child;
  final VoidCallback? onClose;

  /// Stays at the bottom edge (legal links).
  final Widget? footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = isPhonePage(context);
    final form = _form(context, ref, phone);
    return Scaffold(
      backgroundColor: AppColors.surface,
      // The soft keyboard shrinks the body; the form scrolls inside it.
      resizeToAvoidBottomInset: true,
      body: phone
          ? FillOrScroll(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _strip(context),
                  Expanded(child: form),
                ],
              ),
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 5, child: _film(context)),
                Expanded(flex: 4, child: FillOrScroll(child: form)),
              ],
            ),
    );
  }

  Widget _film(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ColoredBox(
      color: AppColors.film,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FilmHoles(),
          const Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: AppSpacing.s4,
                horizontal: AppPageSizes.loginFilmSide,
              ),
              child: ShowPhotoFrame(photo: ShowPhoto.newYork),
            ),
          ),
          const FilmHoles(),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppPageSizes.loginFilmSide,
              AppSpacing.s6,
              AppPageSizes.loginFilmSide,
              AppSpacing.s28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  filmTitle ?? l.loginFilmTitle,
                  style: AppPageText.display(52, color: AppColors.onDock),
                ),
                const SizedBox(height: AppSpacing.s8),
                Text(
                  filmText ?? l.loginSubtitle,
                  style: AppPageText.body(19, color: AppColors.roundDone),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _strip(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    // A phone on its side has no room for the photo.
    if (size.height < AppPageSizes.loginStripMinWindow) {
      return SizedBox(height: top);
    }
    return ColoredBox(
      color: AppColors.film,
      child: Column(
        children: [
          SizedBox(height: top),
          const FilmHoles(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s18),
            child: SizedBox(
              // Tablets: the photo takes the height the form leaves.
              height: size.width < AppPageSizes.loginStripWide
                  ? AppPageSizes.loginStripPhone
                  : size.height * AppPageSizes.loginStripShare,
              child: const ShowPhotoFrame(photo: ShowPhoto.newYork),
            ),
          ),
          const FilmHoles(),
        ],
      ),
    );
  }

  Widget _form(BuildContext context, WidgetRef ref, bool phone) {
    final l = AppLocalizations.of(context);
    final close = onClose;
    final pad = MediaQuery.paddingOf(context);
    final narrow =
        MediaQuery.sizeOf(context).width < AppPageSizes.profileNarrow;
    final side = phone
        ? AppSpacing.s18
        : narrow
        ? AppSpacing.s36
        : AppPageSizes.loginFormSide;
    const space = SizedBox(height: AppSpacing.s12);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side + pad.left,
        phone ? AppSpacing.s12 : AppSpacing.s22,
        side + pad.right,
        AppSpacing.s8 + pad.bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: BrandLogo(
                      size: 32,
                      onTap: ref.read(openHomeProvider),
                    ),
                  ),
                ),
              ),
              if (close != null)
                AppButton(
                  label: l.loginClose,
                  variant: AppButtonVariant.outlined,
                  size: AppButtonSize.nav,
                  onPressed: close,
                ),
            ],
          ),
          space,
          if (!phone) const Spacer(),
          child,
          space,
          const Spacer(),
          ?footer,
        ],
      ),
    );
  }
}

/// Page title inside [LoginFilmShell].
class LoginHeading extends StatelessWidget {
  const LoginHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: AppPageText.display(isPhonePage(context) ? 40 : 50),
    ),
  );
}
