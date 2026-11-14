import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/image_kind_badge.dart';
import '../../../core/widgets/photo_frame.dart';
import '../fake_images.dart';
import '../gallery_section.dart';

class PhotoFrameSection extends StatelessWidget {
  const PhotoFrameSection({super.key});

  Widget _frame(Widget frame) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 320),
    child: frame,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GalleryGroup(
          title: 'Slotlar ve alt yazı',
          child: _frame(
            PhotoFrame(
              topLeft: const ImageKindBadge(
                kind: ImageKind.real,
                label: 'Arşiv',
              ),
              bottomRight: AppIconButton(
                icon: LucideIcons.maximize,
                semanticLabel: 'Büyüt',
                onPressed: () {},
              ),
              caption: const Text('Örnek alt yazı', style: AppTextStyles.body),
              child: const ColoredBox(color: AppColors.mapLand),
            ),
          ),
        ),
        GalleryGroup(
          title: 'Yükleniyor · hata · 1:1',
          child: galleryWrap([
            _frame(const PhotoFrame(image: NeverLoadingImage())),
            _frame(const PhotoFrame(image: FailingImage())),
            _frame(const PhotoFrame(aspectRatio: 1, child: SizedBox.expand())),
          ]),
        ),
      ],
    );
  }
}
