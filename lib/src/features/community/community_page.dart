import 'package:flutter/material.dart';

import '../shared/presentation/placeholder_page.dart';

/// 对应原版 src/features/community/ —— 待重建：帖子流、详情、发布、话题
class CommunityPage extends StatelessWidget {
  const CommunityPage({super.key});

  @override
  Widget build(BuildContext context) => const PlaceholderPage(
        title: '社区',
        hint: '待重建：帖子流（/community/posts）、详情、发布编辑器、话题广场、排行',
        icon: Icons.forum_outlined,
      );
}
