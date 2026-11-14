import 'package:flutter/material.dart';

import '../../../core/widgets/segmented_control.dart';
import '../../../core/widgets/segmented_tabs.dart';
import '../../../core/widgets/select_chip.dart';
import '../gallery_section.dart';

class SelectionSection extends StatefulWidget {
  const SelectionSection({super.key});

  @override
  State<SelectionSection> createState() => _SelectionSectionState();
}

class _SelectionSectionState extends State<SelectionSection> {
  bool _chipA = true;
  bool _chipB = false;
  String _segment = 'a';
  String _tab = 'a';

  static const _options = [
    SegmentedOption(value: 'a', label: 'Dünya'),
    SegmentedOption(value: 'b', label: 'Avrupa'),
    SegmentedOption(value: 'c', label: 'Asya'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GalleryGroup(
          title: 'SelectChip · seçili, seçili değil, alt etiketli, devre dışı',
          child: galleryWrap([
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
              label: 'Seçili devre dışı',
              selected: true,
              onTap: null,
            ),
          ]),
        ),
        GalleryGroup(
          title: 'SegmentedControl',
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SegmentedControl<String>(
              options: _options,
              value: _segment,
              semanticLabel: 'Bölge',
              onChanged: (v) => setState(() => _segment = v),
            ),
          ),
        ),
        GalleryGroup(
          title: 'SegmentedTabs',
          child: SegmentedTabs<String>(
            options: _options,
            value: _tab,
            semanticLabel: 'Sekmeler',
            onChanged: (v) => setState(() => _tab = v),
          ),
        ),
      ],
    );
  }
}
