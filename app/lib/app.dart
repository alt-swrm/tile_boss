import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/preview/preview_page.dart';

class TileBossApp extends StatelessWidget {
  const TileBossApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tile Boss',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const PreviewPage(),
    );
  }
}
