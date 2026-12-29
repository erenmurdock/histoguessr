// A12.1: reads the real text/icon colour and the real ground colour from the
// rendered widget tree and checks WCAG contrast (text >= 4.5, icon >= 3).
// Catches e.g. onAccent drawn on a navy fill (only accent may carry
// onAccent). Disabled states (an Opacity < 1 above the text) are exempt.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/answer_card.dart';
import 'package:histoguessr/core/widgets/guess_side_panel.dart';
import 'package:histoguessr/core/widgets/story_card.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_room_theme.dart';
import 'package:histoguessr/core/widgets/admin_check_cell.dart';
import 'package:histoguessr/core/widgets/admin_form_field.dart';
import 'package:histoguessr/core/widgets/admin_sidebar.dart';
import 'package:histoguessr/core/widgets/admin_tag_chip.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/app_icon_button.dart';
import 'package:histoguessr/core/widgets/avatar_button.dart';
import 'package:histoguessr/core/widgets/avatar_picker.dart';
import 'package:histoguessr/core/widgets/daily_frame.dart';
import 'package:histoguessr/core/widgets/inline_score_bar.dart';
import 'package:histoguessr/core/widgets/option_grid.dart';
import 'package:histoguessr/core/widgets/text_link.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/image_kind_badge.dart';
import 'package:histoguessr/core/widgets/info_pill.dart';
import 'package:histoguessr/core/widgets/nav_link.dart';
import 'package:histoguessr/core/widgets/phone_action_row.dart';
import 'package:histoguessr/core/widgets/phone_tabs.dart';
import 'package:histoguessr/core/widgets/phone_top_bar.dart';
import 'package:histoguessr/core/widgets/pool_badge.dart';
import 'package:histoguessr/core/widgets/app_confirm_dialog.dart';
import 'package:histoguessr/core/widgets/room_code_board.dart';
import 'package:histoguessr/core/widgets/room_code_input.dart';
import 'package:histoguessr/core/widgets/room_guessed_strip.dart';
import 'package:histoguessr/core/widgets/room_identity_card.dart';
import 'package:histoguessr/core/widgets/room_podium.dart';
import 'package:histoguessr/core/widgets/room_ranking_list.dart';
import 'package:histoguessr/core/widgets/room_seats.dart';
import 'package:histoguessr/core/widgets/room_settings_card.dart';
import 'package:histoguessr/core/widgets/room_status_card.dart';
import 'package:histoguessr/core/widgets/room_waiting_tiles.dart';
import 'package:histoguessr/core/widgets/round_boxes.dart';
import 'package:histoguessr/features/room/game/room_game_actions.dart';
import 'package:histoguessr/core/widgets/select_button.dart';
import 'package:histoguessr/core/widgets/segmented_control.dart';
import 'package:histoguessr/core/widgets/segmented_tabs.dart';
import 'package:histoguessr/core/widgets/select_chip.dart';
import 'package:histoguessr/core/widgets/status_badge.dart';
import 'package:histoguessr/l10n/app_localizations.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../widgets/test_helpers.dart';
import 'contrast_test.dart' show contrast;

const double _textMin = 4.5;
const double _iconMin = 3;

/// Composites [top] over [bottom] (both may be translucent; result opaque
/// when [bottom] is).
Color _over(Color top, Color bottom) {
  final a = top.a;
  return Color.from(
    alpha: 1,
    red: top.r * a + bottom.r * (1 - a),
    green: top.g * a + bottom.g * (1 - a),
    blue: top.b * a + bottom.b * (1 - a),
  );
}

/// Fill colour a single ancestor widget paints behind its child, if any.
Color? _fillOf(Widget w) {
  if (w is DecoratedBox && w.position == DecorationPosition.background) {
    final d = w.decoration;
    if (d is BoxDecoration) {
      // A gradient counts as its most opaque stop (worst case for text on
      // a dark fade).
      final g = d.gradient;
      if (g != null) {
        return g.colors.reduce((a, b) => a.a >= b.a ? a : b);
      }
      return d.color;
    }
    if (d is ShapeDecoration) return d.color;
  }
  if (w is ColoredBox) return w.color;
  if (w is Material && w.type != MaterialType.transparency) return w.color;
  return null;
}

class _Finding {
  _Finding(this.what, this.fg, this.bg, this.ratio, this.min);
  final String what;
  final Color fg;
  final Color bg;
  final double ratio;
  final double min;

  @override
  String toString() =>
      '$what: ${fg.toARGB32().toRadixString(16)} on '
      '${bg.toARGB32().toRadixString(16)} = ${ratio.toStringAsFixed(2)} '
      '(needs $min)';
}

/// Checks every text and icon under [root]; returns how many were checked.
int _expectReadable(WidgetTester tester, Finder root, String name) {
  final failures = <_Finding>[];
  var checked = 0;
  final paragraphs = find.descendant(of: root, matching: find.byType(RichText));
  for (final element in paragraphs.evaluate()) {
    var disabled = false;
    var isIcon = false;
    final layers = <Color>[];
    var opaque = false;
    element.visitAncestorElements((a) {
      final w = a.widget;
      if (w is Opacity && w.opacity < 1) disabled = true;
      if (w is Icon) isIcon = true;
      if (!opaque) {
        final fill = _fillOf(w);
        if (fill != null && fill.a > 0) {
          layers.add(fill);
          if (fill.a >= 1) opaque = true;
        }
      }
      return true;
    });
    if (disabled) continue;
    var bg = AppColors.background;
    for (final layer in layers.reversed) {
      bg = _over(layer, bg);
    }
    final paragraph = element.renderObject! as RenderParagraph;
    final colors = <Color>{};
    void visit(InlineSpan span, Color? inherited) {
      final c = span.style?.color ?? inherited;
      if (span is TextSpan && (span.text?.trim().isNotEmpty ?? false)) {
        if (c != null) colors.add(c);
      }
      if (span is TextSpan) {
        for (final child in span.children ?? const <InlineSpan>[]) {
          visit(child, c);
        }
      }
    }

    visit(paragraph.text, null);
    for (final fg in colors) {
      final ink = _over(fg, bg);
      final ratio = contrast(ink, bg);
      final min = isIcon ? _iconMin : _textMin;
      checked++;
      if (ratio < min) {
        failures.add(
          _Finding(
            '$name ${isIcon ? 'icon' : 'text "${paragraph.text.toPlainText()}"'}',
            fg,
            bg,
            ratio,
            min,
          ),
        );
      }
    }
  }
  expect(failures, isEmpty, reason: failures.join('\n'));
  return checked;
}

Future<void> _check(
  WidgetTester tester,
  String name,
  Widget child, {
  bool hover = false,
}) async {
  await pumpApp(tester, child);
  await tester.pump();
  final root = find.byKey(const ValueKey('subject'));
  if (hover) {
    await hoverOver(tester, root);
    await tester.pump();
  }
  final n = _expectReadable(tester, root, name);
  expect(n, greaterThan(0), reason: '$name: nothing was checked');
}

Widget _subject(Widget child) =>
    KeyedSubtree(key: const ValueKey('subject'), child: child);

Widget _localized(Widget child) => Localizations(
  locale: const Locale('tr'),
  delegates: AppLocalizations.localizationsDelegates,
  child: child,
);

void main() {
  test('compositing helper', () {
    expect(
      _over(const Color(0x80000000), const Color(0xFFFFFFFF)).r,
      closeTo(0.5, 0.01),
    );
  });

  group('buttons', () {
    for (final v in AppButtonVariant.values) {
      for (final hover in [false, true]) {
        testWidgets('AppButton ${v.name}${hover ? ' (hover)' : ''}', (
          tester,
        ) async {
          await _check(
            tester,
            'AppButton.${v.name}',
            _subject(
              ColoredBox(
                // The outlined dark button lives on the film top bar.
                color: v == AppButtonVariant.outlineDark
                    ? AppColors.film
                    : AppColors.background,
                child: AppButton(
                  label: 'Devam',
                  variant: v,
                  leadingIcon: LucideIcons.play,
                  trailingIcon: LucideIcons.arrowRight,
                  onPressed: () {},
                ),
              ),
            ),
            hover: hover,
          );
        });
      }
    }

    for (final hover in [false, true]) {
      testWidgets('AppButton dark (Google)${hover ? ' (hover)' : ''}', (
        tester,
      ) async {
        await _check(
          tester,
          'AppButton dark',
          _subject(
            SizedBox(
              width: 360,
              child: AppButton(
                label: 'Google ile devam et',
                variant: AppButtonVariant.dark,
                fullWidth: true,
                onPressed: () {},
              ),
            ),
          ),
          hover: hover,
        );
      });
    }

    for (final v in AppIconButtonVariant.values) {
      testWidgets('AppIconButton ${v.name}', (tester) async {
        await _check(
          tester,
          'AppIconButton.${v.name}',
          _subject(
            AppIconButton(
              icon: LucideIcons.plus,
              semanticLabel: 'Yakınlaştır',
              variant: v,
              onPressed: () {},
            ),
          ),
        );
      });
    }
  });

  group('A12.2 guess screen pieces', () {
    for (final size in FlapSize.values) {
      final onDock = size != FlapSize.small && size != FlapSize.phoneSmall;
      testWidgets('FlapNumber ${size.name}', (tester) async {
        await _check(
          tester,
          'FlapNumber.${size.name}',
          _subject(
            ColoredBox(
              color: onDock ? AppColors.dock : AppColors.surface,
              child: SizedBox(
                width: 380,
                child: FlapNumber(
                  text: onDock ? '1909' : '6.404',
                  minSlots: onDock ? 4 : 5,
                  size: size,
                  separatorColor: onDock
                      ? AppColors.onDock
                      : AppColors.textPrimary,
                  semanticLabel: 'x',
                ),
              ),
            ),
          ),
        );
      });
    }

    for (final phone in [false, true]) {
      testWidgets('RoundBoxes phone=$phone', (tester) async {
        await _check(
          tester,
          'RoundBoxes',
          _subject(
            ColoredBox(
              color: AppColors.surface,
              child: RoundBoxes(
                current: 3,
                total: 5,
                semanticLabel: 'Tur 3 / 5',
                phone: phone,
              ),
            ),
          ),
        );
      });
    }

    for (final selected in [0, 1]) {
      testWidgets('PhoneTabs selected=$selected', (tester) async {
        await _check(
          tester,
          'PhoneTabs',
          _subject(
            ColoredBox(
              color: AppColors.dock,
              child: SizedBox(
                width: 358,
                child: PhoneTabs(
                  labels: const ['Ne zaman?', 'Nerede?'],
                  selected: selected,
                  onChanged: (_) {},
                  semanticLabel: 'Sekmeler',
                ),
              ),
            ),
          ),
        );
      });
    }

    testWidgets('PhoneTopBar (rounds, score, time)', (tester) async {
      await _check(
        tester,
        'PhoneTopBar',
        _subject(
          const SizedBox(
            width: 390,
            child: PhoneTopBar(
              round: 2,
              roundCount: 5,
              roundsSemantic: 'Tur 2 / 5',
              scoreText: '6.404',
              scoreSemantic: 'Toplam puan 6.404',
              timeText: '0:48',
            ),
          ),
        ),
      );
    });

    testWidgets('PhoneActionRow (hint + badge, main button)', (tester) async {
      await _check(
        tester,
        'PhoneActionRow',
        _subject(
          ColoredBox(
            color: AppColors.dock,
            child: SizedBox(
              width: 390,
              child: PhoneActionRow(
                primaryLabel: 'Tahmin et',
                onPrimary: () {},
                asideLabel: 'İpuçları',
                onAside: () {},
                asideCount: 2,
              ),
            ),
          ),
        ),
      );
    });
  });

  group('A13.5 room pieces', () {
    Widget on(Color ground, Widget child, [double width = 400, double? h]) =>
        _subject(
          ColoredBox(
            color: ground,
            child: SizedBox(width: width, height: h, child: child),
          ),
        );

    for (final light in [false, true]) {
      testWidgets('RoomCodeForm onLight=$light', (tester) async {
        final form = on(
          light ? AppColors.surface : AppColors.dock,
          RoomCodeForm(
            title: 'Kodun mu var?',
            hint: 'Arkadaşının gönderdiği 6 karakteri yaz',
            rejectedText: 'Bu karakter kodlarda kullanılmaz',
            fieldLabel: 'Oda kodu',
            actionLabel: 'Odaya gir',
            onSubmit: (_) {},
            onLight: light,
          ),
        );
        await _check(tester, 'RoomCodeForm', form);
        // Also with characters in the boxes and the warning.
        await tester.enterText(
          find.byKey(const ValueKey('room-code-field')),
          'k7m0',
        );
        await tester.pump();
        _expectReadable(
          tester,
          find.byKey(const ValueKey('subject')),
          'RoomCodeForm, typed',
        );
      });
    }

    testWidgets('RoomCodeBoard', (tester) async {
      await _check(
        tester,
        'RoomCodeBoard',
        on(
          AppColors.surface,
          const RoomCodeBoard(
            code: 'K7M3PX',
            label: 'Oda kodu',
            leafHeight: 82,
          ),
        ),
      );
    });

    for (final phone in [false, true]) {
      for (final hover in [false, true]) {
        testWidgets('RoomPlayerCard phone=$phone hover=$hover', (tester) async {
          await _check(
            tester,
            'RoomPlayerCard',
            on(
              AppColors.film,
              RoomPlayerCard(
                seat: 2,
                name: 'Defne',
                status: 'Hazır',
                avatarId: 4,
                ready: true,
                owner: false,
                connected: true,
                semanticLabel: 'Defne',
                phone: phone,
                action: RoomCardAction.remove,
                onTap: () {},
              ),
              phone ? 86 : 206,
              phone ? 147 : 280,
            ),
            hover: hover,
          );
        });

        testWidgets('RoomEmptySeat phone=$phone hover=$hover', (tester) async {
          await _check(
            tester,
            'RoomEmptySeat',
            on(
              AppColors.film,
              RoomEmptySeat(
                label: 'Çağır',
                semanticLabel: 'Boş koltuk',
                onTap: () {},
                phone: phone,
              ),
              phone ? 86 : 206,
              phone ? 147 : 280,
            ),
            hover: hover,
          );
        });
      }
    }

    for (final (outlined, on1) in [
      (false, true),
      (true, true),
      (false, false),
    ]) {
      for (final hover in [false, true]) {
        testWidgets('RoomActionButton outlined=$outlined on=$on1 $hover', (
          tester,
        ) async {
          await _check(
            tester,
            'RoomActionButton',
            on(
              AppColors.film,
              RoomActionButton(
                label: 'Oyunu başlat',
                note: 'En az 2 kişi gerekli',
                onPressed: on1 ? () {} : null,
                height: 84,
                fontSize: 36,
                outlined: outlined,
              ),
            ),
            hover: hover,
          );
        });
      }
    }

    for (final compact in [false, true]) {
      testWidgets('RoomSettingsCard compact=$compact', (tester) async {
        await _check(
          tester,
          'RoomSettingsCard',
          on(
            AppColors.film,
            RoomSettingsCard(
              title: 'Oyun ayarları',
              rows: const [('Tur süresi', '1 dakika'), ('Bölge', 'Dünya')],
              compactLines: compact ? const ['1 dakika, Dünya'] : null,
              changeLabel: 'Değiştir',
              onChange: () {},
            ),
            400,
            300,
          ),
        );
      });
    }

    testWidgets('RoomIdentityCard and row, SelectButton', (tester) async {
      await _check(
        tester,
        'RoomIdentityCard',
        on(
          AppColors.background,
          RoomIdentityCard(
            title: 'Odada böyle görüneceksin',
            avatarId: 5,
            name: 'Ada',
            nameLabel: 'Ad',
            note: 'Profilinden geliyor',
            changeLabel: 'Değiştir',
            errorText: 'En az 3 karakter olmalı.',
            onChange: () {},
          ),
          415,
          320,
        ),
      );
      await _check(
        tester,
        'RoomIdentityRow',
        on(
          AppColors.surface,
          RoomIdentityRow(
            avatarId: 5,
            name: 'Ada',
            nameLabel: 'Odada görünecek adın',
            changeLabel: 'Değiştir',
            onChange: () {},
          ),
        ),
      );
      await _check(
        tester,
        'SelectButton',
        on(
          AppColors.surface,
          SelectButton(label: 'Bölge', value: 'Dünya', onTap: () {}),
          180,
        ),
      );
    });

    testWidgets('AppConfirmDialog', (tester) async {
      await _check(
        tester,
        'AppConfirmDialog',
        _subject(
          const AppConfirmDialog(
            title: 'Defne odadan çıkarılsın mı?',
            body: 'Bu odaya yeniden giremez.',
            confirmLabel: 'Odadan çıkar',
            otherLabel: 'Vazgeç',
            danger: true,
          ),
        ),
      );
    });
  });

  group('A13.6 room pieces', () {
    Future<void> on(
      WidgetTester tester,
      String name,
      Color ground,
      Widget child, [
      double width = 400,
      double? height,
    ]) => _check(
      tester,
      name,
      _subject(
        ColoredBox(
          color: ground,
          child: SizedBox(width: width, height: height, child: child),
        ),
      ),
    );

    testWidgets('who has guessed', (tester) async {
      final faces = [
        for (var i = 1; i <= 3; i++)
          RoomGuessFace(
            seat: i,
            avatarId: i,
            guessed: i == 1,
            connected: i != 3,
            semanticLabel: 'Defne',
          ),
      ];
      await on(
        tester,
        'RoomGuessedStrip',
        AppColors.film,
        RoomGuessedStrip(
          faces: faces,
          count: '1 / 3',
          word: 'tahmin etti',
          semanticLabel: '1 / 3 tahmin etti',
          maxWidth: 500,
        ),
        500,
        60,
      );
    });

    for (final urgent in [false, true]) {
      testWidgets('RoomStatusCard urgent=$urgent', (tester) async {
        await on(
          tester,
          'RoomStatusCard',
          AppColors.film,
          RoomStatusCard(
            round: 3,
            roundCount: 5,
            roundsSemantic: 'Tur 3 / 5',
            clock: RoomClock(
              label: 'Süre',
              text: '0:09',
              semanticLabel: 'Süre',
              urgent: urgent,
            ),
            height: 74,
            horizontalPadding: 16,
          ),
          415,
        );
        await on(
          tester,
          'RoomPhoneBar',
          AppColors.film,
          RoomPhoneBar(
            round: 3,
            roundCount: 5,
            roundsSemantic: 'Tur 3 / 5',
            text: '1 / 3',
            clock: RoomClock(
              label: 'Sıradaki',
              text: '0:09',
              semanticLabel: 'Sıradaki',
              urgent: urgent,
              phone: true,
            ),
          ),
          390,
        );
      });
    }

    testWidgets('RoomWaitingTiles', (tester) async {
      for (final height in [AppRoomSizes.waitTile, AppRoomSizes.waitTileLow]) {
        await on(
          tester,
          'RoomWaitingTiles',
          AppColors.dock,
          RoomWaitingTiles(
            tileHeight: height,
            people: const [
              (
                seat: 1,
                avatarId: 2,
                name: 'Defne',
                status: 'düşünüyor',
                connected: true,
              ),
              (
                seat: 2,
                avatarId: 3,
                name: 'Can',
                status: 'bağlantı yok',
                connected: false,
              ),
            ],
          ),
          380,
        );
      }
    });

    for (final phone in [false, true]) {
      testWidgets('RoomRankingList phone=$phone', (tester) async {
        await on(
          tester,
          'RoomRankingList',
          AppColors.surface,
          RoomRankingList(
            phone: phone,
            rowHeight: 56,
            entries: [
              for (final me in [true, false])
                for (final (i, moved) in const [2, -1, 0, null].indexed)
                  RoomRankingEntry(
                    seat: i + (me ? 1 : 5),
                    rank: i + 1,
                    name: 'Defne',
                    avatarId: 4,
                    note: '517 km',
                    moved: moved,
                    gained: '+8.197',
                    total: '24.310',
                    isMe: me,
                    faded: false,
                    semanticLabel: 'Defne',
                  ),
            ],
          ),
          400,
          460,
        );
      });

      testWidgets('RoomFinishList and RoomPodium phone=$phone', (tester) async {
        await on(
          tester,
          'RoomFinishList',
          AppColors.surface,
          RoomFinishList(
            phone: phone,
            minRow: 56,
            entries: [
              for (final me in [true, false])
                RoomFinishEntry(
                  id: '$me',
                  number: 4,
                  title: 'Defne',
                  note: 'Şimşek',
                  value: '24.310',
                  semanticLabel: 'Defne',
                  avatarId: 4,
                  isMe: me,
                ),
            ],
          ),
          400,
          160,
        );
        await on(
          tester,
          'RoomPodium',
          AppColors.film,
          RoomPodium(
            phone: phone,
            places: [
              for (final rank in const [2, 1, 3])
                RoomPodiumPlace(
                  seat: rank,
                  rank: rank,
                  label: 'Defne',
                  avatarId: 4,
                  total: '24.310',
                  title: rank == 3 ? null : 'Pusula',
                  why: rank == 3 ? null : 'Konumda en çok puan',
                  gone: rank == 3 ? 'Ayrıldı' : null,
                  semanticLabel: 'Defne',
                ),
            ],
          ),
          phone ? 390 : 780,
          phone ? 380 : 520,
        );
      });
    }

    testWidgets('connection bar, error and leave button', (tester) async {
      await on(
        tester,
        'RoomConnectionBar',
        AppColors.film,
        _localized(const RoomConnectionBar(height: 40)),
      );
      await on(
        tester,
        'RoomErrorBox',
        AppColors.film,
        const RoomErrorBox(text: 'Bağlantı kurulamadı.'),
      );
      await on(
        tester,
        'RoomLeaveIcon',
        AppColors.film,
        _localized(RoomLeaveIcon(onPressed: () {})),
        44,
      );
    });
  });

  group('chips, tabs and navigation', () {
    for (final selected in [false, true]) {
      testWidgets('SelectChip selected=$selected', (tester) async {
        await _check(
          tester,
          'SelectChip',
          _subject(
            SelectChip(
              label: 'Avrupa',
              subLabel: '1500–1800',
              selected: selected,
              onTap: () {},
            ),
          ),
        );
      });
    }

    const options = [
      SegmentedOption(value: 0, label: 'Serbest'),
      SegmentedOption(value: 1, label: 'Günlük'),
    ];
    testWidgets('SegmentedTabs', (tester) async {
      await _check(
        tester,
        'SegmentedTabs',
        _subject(
          SegmentedTabs<int>(
            options: options,
            value: 0,
            onChanged: (_) {},
            semanticLabel: 'Mod',
          ),
        ),
      );
    });
    testWidgets('SegmentedControl', (tester) async {
      await _check(
        tester,
        'SegmentedControl',
        _subject(
          SegmentedControl<int>(
            options: options,
            value: 1,
            onChanged: (_) {},
            semanticLabel: 'Mod',
          ),
        ),
      );
    });
    for (final active in [false, true]) {
      testWidgets('NavLink active=$active', (tester) async {
        await _check(
          tester,
          'NavLink',
          _subject(NavLink(label: 'Günlük', active: active, onTap: () {})),
        );
      });
    }
    testWidgets('AdminTagChip', (tester) async {
      await _check(
        tester,
        'AdminTagChip',
        _subject(
          AdminTagChip(tag: 'kopru', removeLabel: 'Kaldır', onRemove: () {}),
        ),
      );
    });
    testWidgets('AdminSidebar (active item + count badge)', (tester) async {
      await _check(
        tester,
        'AdminSidebar',
        _subject(
          SizedBox(
            height: 600,
            child: AdminSidebar(
              items: [
                AdminNavItem(
                  icon: LucideIcons.image,
                  label: 'Görsel havuzu',
                  active: true,
                  onTap: () {},
                ),
                AdminNavItem(
                  icon: LucideIcons.flag,
                  label: 'Bildirilen hatalar',
                  badgeCount: 3,
                  onTap: () {},
                ),
              ],
              brandTag: 'Yönetici',
              backLabel: 'Oyuna dön',
              onBack: () {},
              menuLabel: 'Menü',
            ),
          ),
        ),
      );
    });
  });

  group('badges', () {
    for (final v in StatusBadgeVariant.values) {
      testWidgets('StatusBadge ${v.name}', (tester) async {
        await _check(
          tester,
          'StatusBadge.${v.name}',
          _subject(StatusBadge(label: 'Yayında', variant: v)),
        );
      });
    }
    final pool = <String, Widget>{
      'kindReal': const PoolBadge.kindReal(label: 'Gerçek'),
      'kindAi': const PoolBadge.kindAi(label: 'AI'),
      'published': const PoolBadge.published(label: 'Yayında'),
      'review': const PoolBadge.review(label: 'Kontrolde'),
      'draft': const PoolBadge.draft(label: 'Taslak'),
    };
    for (final e in pool.entries) {
      testWidgets('PoolBadge ${e.key}', (tester) async {
        await _check(tester, 'PoolBadge.${e.key}', _subject(e.value));
      });
    }
    for (final kind in ImageKind.values) {
      testWidgets('ImageKindBadge ${kind.name}', (tester) async {
        await _check(
          tester,
          'ImageKindBadge.${kind.name}',
          _subject(ImageKindBadge(kind: kind, label: 'Gerçek arşiv')),
        );
      });
    }
    testWidgets('InfoPill (icon, highlighted, delta)', (tester) async {
      await _check(
        tester,
        'InfoPill',
        _subject(
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InfoPill(label: 'Puan', value: '12.600', delta: '+5.969'),
              InfoPill(
                label: '',
                value: '01:24',
                icon: LucideIcons.clock,
                highlighted: true,
              ),
            ],
          ),
        ),
      );
    });
  });

  group('A12.4b page pieces', () {
    for (final selected in [false, true]) {
      for (final hover in [false, true]) {
        testWidgets('OptionTile selected=$selected hover=$hover', (
          tester,
        ) async {
          await _check(
            tester,
            'OptionTile',
            _subject(
              SizedBox(
                width: 180,
                child: OptionTile(
                  label: 'Orta Çağ',
                  subLabel: '476–1453',
                  selected: selected,
                  onTap: () {},
                ),
              ),
            ),
            hover: hover,
          );
        });
      }
    }
    for (final style in DailyFrameStyle.values) {
      for (final done in [false, true]) {
        testWidgets('DailyFrame ${style.name} done=$done', (tester) async {
          await _check(
            tester,
            'DailyFrame',
            _subject(
              SizedBox(
                width: style == DailyFrameStyle.small ? 70 : 320,
                height: style == DailyFrameStyle.row ? 64 : 240,
                child: DailyFrame(
                  number: 2,
                  title: '2. kare',
                  semanticLabel: 'Kare 2',
                  style: style,
                  score: done
                      ? const DailyFrameScore(
                          scoreText: '6.404',
                          yearScore: 4000,
                          yearText: '4.000',
                          yearLabel: 'Yıl',
                          placeScore: 2404,
                          placeText: '2.404',
                          placeLabel: 'Yer',
                        )
                      : null,
                ),
              ),
            ),
          );
        });
      }
    }
    for (final onDark in [false, true]) {
      for (final hover in [false, true]) {
        testWidgets('TextLink onDark=$onDark hover=$hover', (tester) async {
          await _check(
            tester,
            'TextLink',
            _subject(
              ColoredBox(
                color: onDark ? AppColors.dock : AppColors.surface,
                child: TextLink(
                  label: 'Hikâyesi',
                  onDark: onDark,
                  strong: !onDark,
                  onTap: () {},
                ),
              ),
            ),
            hover: hover,
          );
        });
      }
      testWidgets('InlineScoreBar onDark=$onDark', (tester) async {
        await _check(
          tester,
          'InlineScoreBar',
          _subject(
            ColoredBox(
              color: onDark ? AppColors.dock : AppColors.surface,
              child: SizedBox(
                width: 240,
                child: InlineScoreBar(
                  label: 'Yıl',
                  value: 1839,
                  valueText: '1.839',
                  semanticLabel: 'Yıl',
                  onDark: onDark,
                ),
              ),
            ),
          ),
        );
      });
    }
    testWidgets('dock button disabled on a dark ground', (tester) async {
      await _check(
        tester,
        'AppButton.disabledOnDark',
        _subject(
          const ColoredBox(
            color: AppColors.film,
            child: AppButton(
              label: 'Yeniden oyna',
              size: AppButtonSize.page,
              onDarkDisabled: true,
              onPressed: null,
            ),
          ),
        ),
      );
    });
  });

  group('avatars and check boxes', () {
    for (final active in [false, true]) {
      testWidgets('AvatarButton initials active=$active', (tester) async {
        await _check(
          tester,
          'AvatarButton',
          _subject(
            AvatarButton(
              initials: 'EM',
              semanticLabel: 'Hesap',
              active: active,
              onTap: () {},
            ),
          ),
        );
      });
    }
    testWidgets('AvatarPicker selected check badge', (tester) async {
      await _check(
        tester,
        'AvatarPicker',
        _subject(
          SizedBox(
            width: 600,
            child: AvatarPicker(
              selected: 3,
              onChanged: (_) {},
              groupLabel: 'Avatar',
              itemLabel: (id) => 'Avatar $id',
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('avatar-check')), findsOneWidget);
    });
    for (final value in [false, true]) {
      testWidgets('AdminCheckCell value=$value', (tester) async {
        await pumpApp(
          tester,
          _subject(AdminCheckCell(value: value, onTap: () {}, label: 'Seç')),
        );
        final root = find.byKey(const ValueKey('subject'));
        // An unchecked box has no icon: nothing to read, which is fine.
        final n = _expectReadable(tester, root, 'AdminCheckCell');
        expect(n, value ? greaterThan(0) : 0);
      });
      testWidgets('AdminCheckbox value=$value', (tester) async {
        await _check(
          tester,
          'AdminCheckbox',
          _subject(
            AdminCheckbox(label: 'Kıyafet', value: value, onChanged: (_) {}),
          ),
        );
      });
    }
  });

  group('A12.2 side cards and the answer card', () {
    testWidgets('AnswerCard (eyebrow, title, source, story, hints)', (
      tester,
    ) async {
      await _check(
        tester,
        'AnswerCard',
        _subject(
          SizedBox(
            width: 460,
            child: ColoredBox(
              color: AppColors.film,
              child: AnswerCard(
                eyebrow: 'Doğru cevap',
                place: 'Galata Köprüsü',
                years: '1905',
                sourceLine: 'Kaynak: Ara Güler · CC BY-SA 4.0',
                story: 'Köprü 1845 yılında ahşap olarak kuruldu.',
                storyLabels: const StoryLabels(
                  title: 'Hikâye',
                  readMore: 'Devamını oku',
                  source: 'Kaynak',
                  close: 'Kapat',
                  newTab: 'yeni sekmede açılır',
                ),
                hintsLabel: 'İpuçları',
                onHints: () {},
              ),
            ),
          ),
        ),
      );
    });

    testWidgets('GuessStatusCard (rounds, score, time)', (tester) async {
      await _check(
        tester,
        'GuessStatusCard',
        _subject(
          SizedBox(
            width: 400,
            child: ColoredBox(
              color: AppColors.film,
              child: GuessStatusCard(
                round: 2,
                roundCount: 5,
                scoreText: '14.559',
                timeText: '0:48',
                height: 64,
                horizontalPadding: 16,
                labels: const GuessStatusLabels(
                  rounds: 'Tur 2 / 5',
                  scoreCaption: 'Puan',
                  scoreSemantic: 'Puan 14.559',
                  timeSemantic: 'Kalan süre 0:48',
                ),
              ),
            ),
          ),
        ),
      );
    });

    testWidgets('DockScoreBar + RoundScorePanel on the navy card', (
      tester,
    ) async {
      await _check(
        tester,
        'RoundScorePanel',
        _subject(
          SizedBox(
            width: 400,
            child: GuessSideCard(
              dark: true,
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const RoundScorePanel(
                    scoreText: '7.590',
                    semanticLabel: 'Bu tur 7.590',
                    outOf: '/ 10.000 puan',
                    penaltyText: 'İpucu −500',
                    flapHeight: 84,
                  ),
                  const SizedBox(height: 12),
                  const DockScoreBar(
                    label: 'Zaman',
                    valueText: '3.573',
                    value: 3573,
                    semanticLabel: 'Zaman puanı',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });

    testWidgets('disabled "Tahmin et" (dockRaised + roundDone)', (
      tester,
    ) async {
      await _check(
        tester,
        'disabled hero',
        _subject(
          const SizedBox(
            width: 300,
            child: ColoredBox(
              color: AppColors.background,
              child: AppButton(
                label: 'Tahmin et',
                size: AppButtonSize.hero,
                onPressed: null,
              ),
            ),
          ),
        ),
      );
    });

    testWidgets('disabled hint buttons look like disabled "Tahmin et"', (
      tester,
    ) async {
      for (final size in [AppButtonSize.heroAside, AppButtonSize.heroPhone]) {
        await _check(
          tester,
          'disabled hint $size',
          _subject(
            SizedBox(
              width: 300,
              child: ColoredBox(
                color: AppColors.background,
                child: AppButton(
                  label: 'İpucu −500',
                  variant: AppButtonVariant.surface,
                  size: size,
                  onPressed: null,
                ),
              ),
            ),
          ),
        );
        final fill = tester
            .widgetList<Container>(
              find.descendant(
                of: find.byType(AppButton),
                matching: find.byType(Container),
              ),
            )
            .map((c) => (c.decoration as BoxDecoration?)?.color)
            .whereType<Color>();
        expect(fill, contains(AppColors.dockRaised));
        final text = tester.widget<Text>(find.text('İpucu −500'));
        expect(text.style?.color, AppColors.roundDone);
        // Not dimmed with opacity.
        expect(
          find.ancestor(
            of: find.text('İpucu −500'),
            matching: find.byWidgetPredicate(
              (w) => w is Opacity && w.opacity < 1,
            ),
          ),
          findsNothing,
        );
      }
    });

    testWidgets('an unfilled (secondary) button on the film is caught', (
      tester,
    ) async {
      await pumpApp(
        tester,
        _subject(
          SizedBox(
            width: 300,
            child: ColoredBox(
              color: AppColors.film,
              child: AppButton(
                label: 'Hikâye',
                size: AppButtonSize.small,
                variant: AppButtonVariant.secondary,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      expect(
        () => _expectReadable(
          tester,
          find.byKey(const ValueKey('subject')),
          'probe',
        ),
        throwsA(isA<TestFailure>()),
      );
    });
  });

  testWidgets('the check itself catches onAccent on a navy fill', (
    tester,
  ) async {
    await pumpApp(
      tester,
      _subject(
        Container(
          color: AppColors.accentText,
          child: const Icon(LucideIcons.check, color: AppColors.onAccent),
        ),
      ),
    );
    expect(
      () => _expectReadable(
        tester,
        find.byKey(const ValueKey('subject')),
        'probe',
      ),
      throwsA(isA<TestFailure>()),
    );
  });
}
