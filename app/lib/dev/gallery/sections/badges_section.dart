import 'package:flutter/material.dart';

import '../../../core/widgets/image_kind_badge.dart';
import '../../../core/widgets/status_badge.dart';
import '../gallery_section.dart';

class BadgesSection extends StatelessWidget {
  const BadgesSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GalleryGroup(
          title: 'StatusBadge',
          child: galleryWrap([
            for (final v in StatusBadgeVariant.values)
              StatusBadge(label: v.name, variant: v),
          ]),
        ),
        GalleryGroup(
          title: 'ImageKindBadge · gerçek, AI',
          child: galleryWrap(const [
            ImageKindBadge(kind: ImageKind.real, label: 'Arşiv fotoğrafı'),
            ImageKindBadge(kind: ImageKind.ai, label: 'AI canlandırma'),
          ]),
        ),
      ],
    );
  }
}
