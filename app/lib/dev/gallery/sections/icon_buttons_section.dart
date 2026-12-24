import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/app_icon_button.dart';
import '../gallery_section.dart';

class IconButtonsSection extends StatelessWidget {
  const IconButtonsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A12.2's surface variant and 48 px size live on the guess screen;
        // they stay out of the gallery so the A1.3 golden does not change.
        for (final v in AppIconButtonVariant.values.where(
          (v) => v != AppIconButtonVariant.surface,
        ))
          GalleryGroup(
            title: v.name,
            child: galleryWrap([
              for (final s in AppIconButtonSize.values.where(
                (s) => s != AppIconButtonSize.large48,
              ))
                AppIconButton(
                  icon: LucideIcons.maximize,
                  semanticLabel: '${v.name} ${s.name}',
                  variant: v,
                  size: s,
                  onPressed: () {},
                ),
              AppIconButton(
                icon: LucideIcons.maximize,
                semanticLabel: '${v.name} devre dışı',
                variant: v,
                onPressed: null,
              ),
            ]),
          ),
      ],
    );
  }
}
