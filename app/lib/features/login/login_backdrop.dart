import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Login background (A7.1a; A12.1): the plain page ground. The design has no
/// gradients or glows.
class LoginBackdrop extends StatelessWidget {
  const LoginBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: ColoredBox(color: AppColors.background),
    );
  }
}
