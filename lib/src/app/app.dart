import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'app_shell.dart';

class VideosHubApp extends StatelessWidget {
  const VideosHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '萝莉岛',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const AppShell(),
    );
  }
}
