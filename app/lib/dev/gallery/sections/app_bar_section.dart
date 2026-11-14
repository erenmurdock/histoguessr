import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/avatar_button.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/info_pill.dart';
import '../../../core/widgets/nav_link.dart';
import '../../../core/widgets/round_progress_dots.dart';
import '../gallery_section.dart';

class AppBarSection extends StatefulWidget {
  const AppBarSection({super.key});

  @override
  State<AppBarSection> createState() => _AppBarSectionState();
}

class _AppBarSectionState extends State<AppBarSection> {
  int _nav = 0;
  bool _avatarActive = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GalleryGroup(
          title: 'AppHeader',
          child: AppHeader(
            leading: BrandLogo(onTap: () {}),
            trailing: [
              for (var i = 0; i < 3; i++)
                NavLink(
                  label: const ['Oyna', 'Sıralama', 'Hakkında'][i],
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
        GalleryGroup(
          title: 'BrandLogo',
          child: galleryWrap(const [BrandLogo(), BrandLogo(size: 40)]),
        ),
        GalleryGroup(
          title: 'NavLink · normal, aktif, devre dışı',
          child: galleryWrap([
            NavLink(label: 'Normal', onTap: () {}),
            NavLink(label: 'Aktif', active: true, onTap: () {}),
            const NavLink(label: 'Devre dışı', onTap: null),
          ]),
        ),
        GalleryGroup(
          title: 'AvatarButton · normal, aktif, devre dışı',
          child: galleryWrap([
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
        GalleryGroup(
          title: 'InfoPill · ikonlu, düz, vurgulu',
          child: galleryWrap(const [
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
        GalleryGroup(
          title: 'RoundProgressDots · tur 1, 3, 5',
          child: galleryWrap(const [
            RoundProgressDots(total: 5, current: 1, semanticLabel: 'Tur'),
            RoundProgressDots(total: 5, current: 3, semanticLabel: 'Tur'),
            RoundProgressDots(total: 5, current: 5, semanticLabel: 'Tur'),
          ]),
        ),
      ],
    );
  }
}
