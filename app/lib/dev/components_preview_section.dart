// Temporary developer section. Exempt from the l10n rule; not shown in
// production. Becomes the gallery page in A1.3.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/widgets/app_button.dart';
import '../core/widgets/app_card.dart';
import '../core/widgets/app_header.dart';
import '../core/widgets/app_icon_button.dart';
import '../core/widgets/avatar_button.dart';
import '../core/widgets/brand_logo.dart';
import '../core/widgets/image_kind_badge.dart';
import '../core/widgets/info_pill.dart';
import '../core/widgets/nav_link.dart';
import '../core/widgets/photo_frame.dart';
import '../core/widgets/round_progress_dots.dart';
import '../core/widgets/score_bar.dart';
import '../core/widgets/score_square.dart';
import '../core/widgets/segmented_control.dart';
import '../core/widgets/segmented_tabs.dart';
import '../core/widgets/select_chip.dart';
import '../core/widgets/status_badge.dart';

class ComponentsPreviewSection extends StatefulWidget {
  const ComponentsPreviewSection({super.key});

  @override
  State<ComponentsPreviewSection> createState() =>
      _ComponentsPreviewSectionState();
}

class _ComponentsPreviewSectionState extends State<ComponentsPreviewSection> {
  bool _chipA = true;
  bool _chipB = false;
  String _segment = 'a';
  String _tab = 'a';
  int _nav = 0;
  bool _avatarActive = false;

  static const _options = [
    SegmentedOption(value: 'a', label: 'Dünya'),
    SegmentedOption(value: 'b', label: 'Avrupa'),
    SegmentedOption(value: 'c', label: 'Asya'),
  ];

  Widget _group(String title, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTextStyles.overline.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: AppSpacing.s12),
        child,
      ],
    ),
  );

  Widget _wrap(List<Widget> children) => Wrap(
    spacing: AppSpacing.s16,
    runSpacing: AppSpacing.s16,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: children,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _group(
          'AppHeader · BrandLogo · NavLink · AvatarButton',
          AppHeader(
            leading: BrandLogo(onTap: () {}),
            trailing: [
              for (var i = 0; i < 3; i++)
                NavLink(
                  label: ['Oyna', 'Sıralama', 'Hakkında'][i],
                  active: _nav == i,
                  onTap: () => setState(() => _nav = i),
                ),
              AvatarButton(
                initials: 'EM',
                semanticLabel: 'Profil',
                active: _avatarActive,
                onTap: () => setState(() => _avatarActive = !_avatarActive),
              ),
            ],
          ),
        ),
        _group(
          'BrandLogo boyutları · AvatarButton durumları',
          _wrap([
            const BrandLogo(),
            const BrandLogo(size: 40),
            AvatarButton(initials: 'AB', semanticLabel: 'Normal', onTap: () {}),
            AvatarButton(
              initials: 'AB',
              semanticLabel: 'Aktif',
              active: true,
              onTap: () {},
            ),
            const AvatarButton(
              initials: 'AB',
              semanticLabel: 'Devre dışı',
              onTap: null,
            ),
          ]),
        ),
        _group(
          'InfoPill',
          _wrap(const [
            InfoPill(label: 'Tur', value: '3/5', icon: LucideIcons.flag),
            InfoPill(label: 'Puan', value: '12.480'),
            InfoPill(
              label: 'Süre',
              value: '00:42',
              icon: LucideIcons.clock,
              highlighted: true,
            ),
          ]),
        ),
        _group(
          'RoundProgressDots',
          _wrap(const [
            RoundProgressDots(total: 5, current: 1, semanticLabel: 'Tur'),
            RoundProgressDots(total: 5, current: 3, semanticLabel: 'Tur'),
            RoundProgressDots(total: 5, current: 5, semanticLabel: 'Tur'),
          ]),
        ),
        _group(
          'AppButton · varyant × boyut',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final v in AppButtonVariant.values) ...[
                _wrap([
                  for (final s in AppButtonSize.values)
                    AppButton(
                      label: '${v.name} ${s.name}',
                      variant: v,
                      size: s,
                      onPressed: () {},
                    ),
                  AppButton(
                    label: '${v.name} ikonlu',
                    variant: v,
                    leadingIcon: LucideIcons.play,
                    trailingIcon: LucideIcons.arrowRight,
                    onPressed: () {},
                  ),
                  AppButton(
                    label: '${v.name} devre dışı',
                    variant: v,
                    onPressed: null,
                  ),
                ]),
                const SizedBox(height: AppSpacing.s12),
              ],
              AppButton(
                label: 'Tam genişlik',
                size: AppButtonSize.large,
                fullWidth: true,
                onPressed: () {},
              ),
            ],
          ),
        ),
        _group(
          'AppIconButton',
          _wrap([
            for (final v in AppIconButtonVariant.values)
              for (final s in AppIconButtonSize.values)
                AppIconButton(
                  icon: LucideIcons.maximize,
                  semanticLabel: '${v.name} ${s.name}',
                  variant: v,
                  size: s,
                  onPressed: () {},
                ),
            const AppIconButton(
              icon: LucideIcons.maximize,
              semanticLabel: 'Devre dışı',
              onPressed: null,
            ),
          ]),
        ),
        _group(
          'SelectChip',
          _wrap([
            SelectChip(
              label: 'Antik',
              selected: _chipA,
              onTap: () => setState(() => _chipA = !_chipA),
            ),
            SelectChip(
              label: 'Ortaçağ',
              subLabel: '500–1500',
              selected: _chipB,
              onTap: () => setState(() => _chipB = !_chipB),
            ),
            const SelectChip(label: 'Devre dışı', selected: false, onTap: null),
            const SelectChip(
              label: 'Seçili pasif',
              selected: true,
              onTap: null,
            ),
          ]),
        ),
        _group(
          'SegmentedControl',
          SizedBox(
            width: 480,
            child: SegmentedControl<String>(
              options: _options,
              value: _segment,
              semanticLabel: 'Bölge',
              onChanged: (v) => setState(() => _segment = v),
            ),
          ),
        ),
        _group(
          'SegmentedTabs',
          SegmentedTabs<String>(
            options: _options,
            value: _tab,
            semanticLabel: 'Sekmeler',
            onChanged: (v) => setState(() => _tab = v),
          ),
        ),
        _group(
          'AppCard',
          _wrap(const [
            SizedBox(width: 220, child: AppCard(child: Text('standard'))),
            SizedBox(
              width: 220,
              child: AppCard(
                variant: AppCardVariant.highlight,
                child: Text('highlight'),
              ),
            ),
            SizedBox(
              width: 220,
              child: AppCard(
                variant: AppCardVariant.inset,
                child: Text('inset'),
              ),
            ),
          ]),
        ),
        _group(
          'StatusBadge',
          _wrap([
            for (final v in StatusBadgeVariant.values)
              StatusBadge(label: v.name, variant: v),
          ]),
        ),
        _group(
          'ImageKindBadge',
          _wrap(const [
            ImageKindBadge(kind: ImageKind.real, label: 'Arşiv fotoğrafı'),
            ImageKindBadge(kind: ImageKind.ai, label: 'AI canlandırma'),
          ]),
        ),
        _group(
          'PhotoFrame · slotlar · hata',
          _wrap([
            SizedBox(
              width: 360,
              child: PhotoFrame(
                topLeft: const ImageKindBadge(
                  kind: ImageKind.real,
                  label: 'Arşiv',
                ),
                bottomRight: AppIconButton(
                  icon: LucideIcons.maximize,
                  semanticLabel: 'Büyüt',
                  onPressed: () {},
                ),
                caption: const Text(
                  'Örnek alt yazı',
                  style: AppTextStyles.body,
                ),
                child: const ColoredBox(color: AppColors.mapLand),
              ),
            ),
            const SizedBox(
              width: 240,
              child: PhotoFrame(aspectRatio: 1, child: SizedBox.expand()),
            ),
            SizedBox(
              width: 240,
              child: PhotoFrame(
                image: MemoryImage(Uint8List.fromList(const [0, 1, 2])),
              ),
            ),
          ]),
        ),
        _group(
          'ScoreBar · ScoreSquare',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(
                width: 360,
                child: ScoreBar(value: 3200, semanticLabel: 'Yıl puanı'),
              ),
              const SizedBox(height: AppSpacing.s12),
              const SizedBox(
                width: 360,
                child: ScoreBar(
                  value: 4100,
                  height: 6,
                  semanticLabel: 'Konum puanı',
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
              _wrap([
                for (final s in [0, 999, 1000, 2500, 4000])
                  ScoreSquare(score: s, semanticLabel: '$s'),
                const ScoreSquare(score: 4500, size: 40, semanticLabel: '4500'),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}
