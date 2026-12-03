import 'package:flutter/material.dart';

import '../features/ai/ai_page.dart';
import '../features/community/community_page.dart';
import '../features/home/home_page.dart';
import '../features/profile/profile_page.dart';
import '../features/shorts/shorts_page.dart';

/// 底部 5 Tab 外壳（对应原版 src/app/app_shell.dart）
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const _tabs = <_TabSpec>[
    _TabSpec('首页', 'assets/icons/home.png', 'assets/icons/home_active.png'),
    _TabSpec('视频', 'assets/icons/tab-douyin.png', 'assets/icons/tab-douyin-active.png'),
    _TabSpec('社区', 'assets/icons/tab-community.png', 'assets/icons/tab-community-active.png'),
    _TabSpec('AI', 'assets/icons/tab-ai.png', 'assets/icons/ai_active.png'),
    _TabSpec('我的', 'assets/icons/tab-mine.png', 'assets/icons/tab-mine-active.png'),
  ];

  static const _pages = <Widget>[
    HomePage(),
    ShortsPage(),
    CommunityPage(),
    AiPage(),
    ProfilePage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: _BottomBar(
        index: _index,
        tabs: _tabs,
        onTap: (i) => setState(() => _index = i),
      ),
    );
  }
}

class _TabSpec {
  const _TabSpec(this.label, this.icon, this.activeIcon);
  final String label;
  final String icon;
  final String activeIcon;
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.tabs, required this.onTap});

  final int index;
  final List<_TabSpec> tabs;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant.withOpacity(0.3))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          i == index ? tabs[i].activeIcon : tabs[i].icon,
                          width: 24,
                          height: 24,
                          color: i == index ? scheme.primary : null,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          tabs[i].label,
                          style: TextStyle(
                            fontSize: 11,
                            color: i == index ? scheme.primary : scheme.outline,
                            fontWeight: i == index ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
