import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/score_bar.dart';
import '../../../core/widgets/score_square.dart';
import '../gallery_section.dart';

class ScoreSection extends StatelessWidget {
  const ScoreSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GalleryGroup(
          title: 'ScoreBar · yükseklik 8 ve 6',
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: const Column(
              children: [
                ScoreBar(value: 3200, semanticLabel: 'Yıl puanı'),
                SizedBox(height: AppSpacing.s12),
                ScoreBar(value: 4100, height: 6, semanticLabel: 'Konum puanı'),
                SizedBox(height: AppSpacing.s12),
                ScoreBar(value: 0, semanticLabel: 'Boş'),
                SizedBox(height: AppSpacing.s12),
                ScoreBar(value: 5000, semanticLabel: 'Dolu'),
              ],
            ),
          ),
        ),
        GalleryGroup(
          title: 'ScoreSquare · 0, 999, 1000, 2500, 4000 (36) ve 4500 (40)',
          child: galleryWrap([
            for (final s in const [0, 999, 1000, 2500, 4000])
              ScoreSquare(score: s, semanticLabel: '$s'),
            const ScoreSquare(score: 4500, size: 40, semanticLabel: '4500'),
          ]),
        ),
      ],
    );
  }
}
