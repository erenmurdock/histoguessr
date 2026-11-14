// Developer-only component gallery. Exempt from the l10n rule (lib/dev) and
// never shown in production.
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/nav_link.dart';
import '../../core/widgets/segmented_control.dart';
import '../../core/widgets/segmented_tabs.dart';
import 'gallery_section.dart';
import 'sections/app_bar_section.dart';
import 'sections/badges_section.dart';
import 'sections/buttons_section.dart';
import 'sections/cards_section.dart';
import 'sections/colors_section.dart';
import 'sections/icon_buttons_section.dart';
import 'sections/photo_frame_section.dart';
import 'sections/radius_section.dart';
import 'sections/score_section.dart';
import 'sections/selection_section.dart';
import 'sections/spacing_section.dart';
import 'sections/text_styles_section.dart';

/// Preview frame width. `full` uses the whole window.
enum GalleryWidth {
  desktop('Masaüstü 1440', 1440),
  mobile('Mobil 390', 390),
  full('Tam', null);

  const GalleryWidth(this.label, this.width);

  final String label;
  final double? width;
}

class _Entry {
  const _Entry(this.label, this.builder);

  final String label;
  final Widget Function() builder;
}

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  /// Section titles, in page order.
  static const List<String> sectionTitles = [
    'Renkler',
    'Yazı stilleri',
    'Boşluklar',
    'Köşeler',
    'Üst bar',
    'Düğmeler',
    'İkon düğmeleri',
    'Seçim',
    'Kartlar',
    'Rozetler',
    'Görsel çerçevesi',
    'Puan',
  ];

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  static final List<_Entry> _entries = [
    _Entry('Renkler', () => const ColorsSection()),
    _Entry('Yazı stilleri', () => const TextStylesSection()),
    _Entry('Boşluklar', () => const SpacingSection()),
    _Entry('Köşeler', () => const RadiusSection()),
    _Entry('Üst bar', () => const AppBarSection()),
    _Entry('Düğmeler', () => const ButtonsSection()),
    _Entry('İkon düğmeleri', () => const IconButtonsSection()),
    _Entry('Seçim', () => const SelectionSection()),
    _Entry('Kartlar', () => const CardsSection()),
    _Entry('Rozetler', () => const BadgesSection()),
    _Entry('Görsel çerçevesi', () => const PhotoFrameSection()),
    _Entry('Puan', () => const ScoreSection()),
  ];

  late final List<GlobalKey> _keys = List.generate(
    _entries.length,
    (_) => GlobalKey(),
  );

  GalleryWidth _width = GalleryWidth.full;
  int _active = 0;

  void _scrollTo(int index) {
    setState(() => _active = index);
    final context = _keys[index].currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      alignment: 0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Widget _horizontal(Widget child) =>
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: child);

  Widget _controls() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s16,
        vertical: AppSpacing.s8,
      ),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.border,
            width: AppSizes.borderWidth,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            children: [
              for (var i = 0; i < _entries.length; i++)
                NavLink(
                  label: _entries[i].label,
                  active: _active == i,
                  onTap: () => _scrollTo(i),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          _horizontal(
            SegmentedTabs<GalleryWidth>(
              options: [
                for (final w in GalleryWidth.values)
                  SegmentedOption(value: w, label: w.label),
              ],
              value: _width,
              semanticLabel: 'Genişlik',
              onChanged: (w) => setState(() => _width = w),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(double frameWidth) {
    final compact =
        AppSizes.screenSizeForWidth(frameWidth) == ScreenSize.compact;
    return Padding(
      padding: EdgeInsets.all(
        compact ? AppSizes.pagePaddingMobile : AppSizes.pagePaddingDesktop,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _entries.length; i++)
            GallerySection(
              key: _keys[i],
              title: _entries[i].label,
              child: _entries[i].builder(),
            ),
        ],
      ),
    );
  }

  Widget _frame(BoxConstraints constraints) {
    final target = _width.width ?? constraints.maxWidth;
    final mq = MediaQuery.of(context);
    final framed = MediaQuery(
      data: mq.copyWith(size: Size(target, mq.size.height)),
      child: Container(
        key: const ValueKey('gallery-frame'),
        width: target,
        decoration: BoxDecoration(
          border: Border.all(
            color: AppColors.border,
            width: AppSizes.borderWidth,
          ),
        ),
        child: _content(target),
      ),
    );
    if (target > constraints.maxWidth) {
      return _horizontal(framed);
    }
    return Center(child: framed);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          _controls(),
          Expanded(
            child: SingleChildScrollView(
              child: LayoutBuilder(
                builder: (context, constraints) => _frame(constraints),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
