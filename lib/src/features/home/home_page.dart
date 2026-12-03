import 'package:flutter/material.dart';

import '../shared/presentation/placeholder_page.dart';

/// 对应原版 src/features/home/ —— 待重建：banner 位、推荐流、分类入口
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => const PlaceholderPage(
        title: '首页',
        hint: '待重建：顶部 banner（/ad/list）、推荐流（/recommend）、分类入口',
        icon: Icons.home_outlined,
      );
}
