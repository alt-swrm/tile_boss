import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/last_template.dart';
import 'core/settings.dart';
import 'core/theme/app_theme.dart';
import 'features/home/home_shell.dart';

class TileBossApp extends ConsumerWidget {
  const TileBossApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(lastTemplateProvider);
    return MaterialApp(
      title: 'Tile Boss',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      themeAnimationDuration: const Duration(milliseconds: 350),
      home: const HomeShell(),
    );
  }
}
