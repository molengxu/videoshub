import 'package:flutter/material.dart';

import '../shared/presentation/placeholder_page.dart';

/// 对应原版 src/features/ai/ —— 待重建：AI 角色、AI 工厂、对话流、角色皮肤购买
class AiPage extends StatelessWidget {
  const AiPage({super.key});

  @override
  Widget build(BuildContext context) => const PlaceholderPage(
        title: 'AI',
        hint: '待重建：角色列表（/ai/characters）、对话（/ai/chat/stream）、AI 工厂、皮肤购买（按金币计费）',
        icon: Icons.auto_awesome_outlined,
      );
}
