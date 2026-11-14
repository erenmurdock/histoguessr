@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/dev/gallery/sections/app_bar_section.dart';
import 'package:histoguessr/dev/gallery/sections/badges_section.dart';
import 'package:histoguessr/dev/gallery/sections/buttons_section.dart';
import 'package:histoguessr/dev/gallery/sections/cards_section.dart';
import 'package:histoguessr/dev/gallery/sections/icon_buttons_section.dart';
import 'package:histoguessr/dev/gallery/sections/photo_frame_section.dart';
import 'package:histoguessr/dev/gallery/sections/score_section.dart';
import 'package:histoguessr/dev/gallery/sections/selection_section.dart';

import '../helpers/golden_helpers.dart';

Widget _padded(Widget child) =>
    Padding(padding: const EdgeInsets.all(24), child: child);

Widget _button(AppButtonVariant variant) => _padded(
  AppButton(
    label: 'Başla',
    variant: variant,
    size: AppButtonSize.large,
    onPressed: () {},
  ),
);

void main() {
  group('component goldens', () {
    final groups = <String, (Widget, Size)>{
      'app_bar_parts': (const AppBarSection(), const Size(1000, 720)),
      'buttons': (const ButtonsSection(), const Size(1000, 1040)),
      'icon_buttons': (const IconButtonsSection(), const Size(520, 280)),
      'selection': (const SelectionSection(), const Size(760, 400)),
      'cards': (const CardsSection(), const Size(760, 130)),
      'badges': (const BadgesSection(), const Size(620, 270)),
      'photo_frame': (const PhotoFrameSection(), const Size(1100, 740)),
      'score': (const ScoreSection(), const Size(620, 350)),
    };

    groups.forEach((name, spec) {
      testWidgets(name, (tester) async {
        await expectGolden(tester, _padded(spec.$1), name: name, size: spec.$2);
      }, tags: ['golden']);
    });
  });

  group('interaction state goldens', () {
    const size = Size(240, 120);
    final button = find.byType(AppButton);

    for (final variant in [
      AppButtonVariant.primary,
      AppButtonVariant.secondary,
    ]) {
      testWidgets('${variant.name} hover', (tester) async {
        await expectGolden(
          tester,
          _button(variant),
          name: 'button_${variant.name}_hover',
          size: size,
          act: (t) => hoverGolden(t, button),
        );
      }, tags: ['golden']);

      testWidgets('${variant.name} keyboard focus', (tester) async {
        await expectGolden(
          tester,
          _button(variant),
          name: 'button_${variant.name}_focus',
          size: size,
          act: focusNextGolden,
        );
      }, tags: ['golden']);
    }
  });
}
