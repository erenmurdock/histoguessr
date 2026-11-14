import 'package:flutter/material.dart';

import '../../../core/widgets/app_card.dart';
import '../gallery_section.dart';

class CardsSection extends StatelessWidget {
  const CardsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return galleryWrap([
      for (final v in AppCardVariant.values)
        SizedBox(
          width: 220,
          child: AppCard(variant: v, child: Text(v.name)),
        ),
    ]);
  }
}
