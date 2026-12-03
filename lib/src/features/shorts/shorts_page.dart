import 'package:flutter/material.dart';

import '../shared/presentation/placeholder_page.dart';

/// 对应原版 src/features/shorts/ + src/features/video/ —— 待重建：短视频流、播放器、贴片广告
class ShortsPage extends StatelessWidget {
  const ShortsPage({super.key});

  @override
  Widget build(BuildContext context) => const PlaceholderPage(
        title: '视频',
        hint: '待重建：上下滑短视频流、播放页、进度上报、贴片广告（需接 media_kit + mpv）',
        icon: Icons.play_circle_outline,
      );
}
