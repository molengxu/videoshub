import 'package:flutter/material.dart';

/// 主题占位：原版主题由 `/config/theme` 远程下发，这里给一个中性暗色底，
/// 接回远程配置后替换即可（对应原文件 src/core/theme/videos_hub_theme.dart）。
class AppTheme {
  const AppTheme._();

  static const seed = Color(0xFF7A5CFF);
  static const background = Color(0xFF0F0F13);

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
    );
  }
}
