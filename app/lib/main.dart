import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'dev/gallery/gallery_page.dart';
import 'dev/storage/storage_check_page.dart';

/// `--dart-define=DEV_PAGE=storage` opens the R2 check page (dev only).
const String _devPage = String.fromEnvironment('DEV_PAGE');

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
      home: _devPage == 'storage'
          ? const StorageCheckPage()
          : const GalleryPage(),
    );
  }
}
