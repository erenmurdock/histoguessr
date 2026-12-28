import 'package:flutter/material.dart';

import 'flap_number.dart';

/// The room's code on navy leaves (A13.5). Read out letter by letter.
class RoomCodeBoard extends StatelessWidget {
  const RoomCodeBoard({
    super.key,
    required this.code,
    required this.label,
    required this.leafHeight,
  });

  final String code;

  /// "Room code".
  final String label;
  final double leafHeight;

  @override
  Widget build(BuildContext context) => FlapNumber(
    text: code,
    size: FlapSize.board,
    semanticLabel: '$label: ${code.split('').join(' ')}',
    leafHeight: leafHeight,
    navy: true,
  );
}
