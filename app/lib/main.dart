import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'dev/theme_preview_page.dart';

void main() {
  runApp(const HistoGuessrApp());
}

class HistoGuessrApp extends StatelessWidget {
  const HistoGuessrApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HistoGuessr',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      home: const ThemePreviewPage(),
    );
  }
}
