import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/config/env.dart';
import '../../pay/coin_recharge_page.dart';
import '../../pay/pay_api.dart';
import '../../pay/pay_service.dart';

/// 对应原版 src/features/profile/ —— 已接好充值入口，其余菜单待重建
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final PayApi _api = PayApi(
    dio: Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 20),
    )),
    baseUrl: Env.apiBaseUrl,
  );

  late final PayService _service = PayService(api: _api);

  int _balance = 0;

  Future<void> _openRecharge() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CoinRechargePage(
          service: _service,
          deviceId: Env.deviceId,
          onBalanceChanged: (b) => setState(() => _balance = b),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: [
                ClipOval(
                  child: Image.asset(
                    'assets/images/default-avatar.png',
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('未登录', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text('待接入 /auth/login', style: TextStyle(color: scheme.outline, fontSize: 12)),
                  ],
                ),
                const Spacer(),
                Chip(
                  avatar: const Icon(Icons.toll, size: 16),
                  label: Text('$_balance'),
                ),
              ],
            ),
          ),
          _Tile(
            icon: Icons.account_balance_wallet_outlined,
            title: '金币充值',
            subtitle: '充值 / 流水 / 兑换码',
            onTap: _openRecharge,
          ),
          _Tile(
            icon: Icons.workspace_premium_outlined,
            title: '会员中心',
            subtitle: '待重建：VIP / SVIP / 超级 SVIP 档位',
            onTap: () => _todo('会员中心'),
          ),
          _Tile(
            icon: Icons.receipt_long_outlined,
            title: '我的购买',
            subtitle: '待重建：/member/purchases',
            onTap: () => _todo('我的购买'),
          ),
          _Tile(
            icon: Icons.settings_outlined,
            title: '设置',
            subtitle: '待重建：账号、客服、协议、清理缓存',
            onTap: () => _todo('设置'),
          ),
        ],
      ),
    );
  }

  void _todo(String name) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$name 尚未重建，先按报告里的原文件名补页面')));
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, this.subtitle, this.onTap});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
