import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/app_button.dart';
import '../gallery_section.dart';

class ButtonsSection extends StatelessWidget {
  const ButtonsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A12.2's dock and surface variants and its guess-screen sizes are not
        // part of the gallery (its golden stays as it was).
        for (final v in AppButtonVariant.values.where(
          (v) => v != AppButtonVariant.dock && v != AppButtonVariant.surface,
        ))
          GalleryGroup(
            title: v.name,
            child: galleryWrap([
              // `cta` (admin page action, A8.1b) is not part of the gallery.
              for (final s in AppButtonSize.values.where(
                (s) => const [
                  AppButtonSize.small,
                  AppButtonSize.medium,
                  AppButtonSize.large,
                  AppButtonSize.xlarge,
                ].contains(s),
              ))
                AppButton(
                  label: '${v.name} ${s.name}',
                  variant: v,
                  size: s,
                  onPressed: () {},
                ),
              AppButton(
                label: 'İkonlu',
                variant: v,
                leadingIcon: LucideIcons.play,
                trailingIcon: LucideIcons.arrowRight,
                onPressed: () {},
              ),
              AppButton(label: 'Devre dışı', variant: v, onPressed: null),
            ]),
          ),
        GalleryGroup(
          title: 'Tam genişlik',
          child: AppButton(
            label: 'Tam genişlik',
            size: AppButtonSize.large,
            fullWidth: true,
            onPressed: () {},
          ),
        ),
      ],
    );
  }
}
