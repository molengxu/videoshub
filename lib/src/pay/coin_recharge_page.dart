import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'pay_models.dart';
import 'pay_service.dart';

/// 金币充值页（按原版 `coin_recharge_page.dart` 的结构与交互重建）
///
/// 保留的原始交互要点：
/// 1. 套餐网格展示"到账 N + 赠 M"，支付宝渠道额外赠送单独标角标；
/// 2. 金额一律显示服务端下发值，客户端不参与定价；
/// 3. 支付全程只有一张订单，中途放弃后可"继续支付"复用同一 orderNo；
/// 4. 支付成功后回调外层刷新余额（原版 coin_balance_sync 的位置）。
class CoinRechargePage extends StatefulWidget {
  const CoinRechargePage({
    super.key,
    required this.service,
    required this.deviceId,
    this.platform = 'android',
    this.onBalanceChanged,
    this.launcher,
  });

  final PayService service;
  final String deviceId;
  final String platform;
  final ValueChanged<int>? onBalanceChanged;

  /// 可注入自定义收银台（默认用系统内置 WebView 打开）
  final CashierLauncher? launcher;

  @override
  State<CoinRechargePage> createState() => _CoinRechargePageState();
}

class _CoinRechargePageState extends State<CoinRechargePage> {
  bool _loading = true;
  String? _error;
  int _balance = 0;
  List<CoinPackage> _packages = const [];
  bool _busy = false;
  String _busyText = '处理中…';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.service.api.getCoinPackages();
      if (!mounted) return;
      setState(() {
        _packages = r.packages;
        _balance = r.balance;
        _loading = false;
      });
    } on PayException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  /// 打开收银台。默认走系统内置 WebView：Future 在用户关闭页面后才完成，
  /// 正好作为"从收银台返回"的信号。
  Future<void> _openCashier(String url) async {
    final launcher = widget.launcher;
    if (launcher != null) return launcher(url);
    await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
  }

  Future<void> _onPackageTap(CoinPackage pkg) async {
    if (_busy) return;
    final channel = await _pickChannel(pkg);
    if (channel == null) return;

    PrepareResult pre;
    try {
      pre = await widget.service.api.prepareCoinOrder(
        packageId: pkg.packageId,
        channel: channel,
        platform: widget.platform,
      );
    } on PayException catch (e) {
      _toast(e.message);
      return;
    }

    if (!pre.ok) {
      _toast(_prepareReasonText(pre.reason));
      return;
    }
    if (!pre.confirm.enabled) {
      // 服务端未要求二次确认，直接进入支付
    } else {
      final agreed = await _confirm(pre.confirm, pkg, channel);
      if (agreed != true) return;
    }

    setState(() {
      _busy = true;
      _busyText = '正在创建订单…';
    });

    try {
      final outcome = await widget.service.rechargeCoin(
        package: pkg,
        channel: channel,
        deviceId: widget.deviceId,
        platform: widget.platform,
        prepared: pre,
        launchCashier: (url) async {
          if (mounted) setState(() => _busyText = '请在收银台完成支付…');
          await _openCashier(url);
        },
        onConfirm: (cfg) => Future.value(true), // 已在上面确认过
      );

      if (!mounted) return;
      setState(() => _busy = false);

      if (outcome.isSuccess) {
        widget.onBalanceChanged?.call(outcome.status?.balance ?? _balance);
        await _load();
        _toast(outcome.message);
      } else if (outcome.state == RechargeState.pending) {
        _showPendingDialog(outcome);
      } else {
        _toast(outcome.message);
      }
    } on PayException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('支付未完成，请稍后重试');
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<PayChannel?> _pickChannel(CoinPackage pkg) async {
    return showModalBottomSheet<PayChannel>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ChannelSheet(package: pkg),
    );
  }

  Future<bool?> _confirm(PaymentOrderConfirmConfig cfg, CoinPackage pkg, PayChannel channel) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(cfg.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${pkg.totalCoinFor(channel)} 金币 · ${pkg.priceLabel} · ${channel.label}'),
            if (cfg.body.isNotEmpty) ...[const SizedBox(height: 12), Text(cfg.body)],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(cfg.cancelText)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(cfg.confirmText)),
        ],
      ),
    );
  }

  void _showPendingDialog(RechargeOutcome outcome) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('支付结果确认中'),
        content: Text(outcome.message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('知道了'),
          ),
          if (outcome.order != null)
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final order = outcome.order!;
                try {
                  final settled = await widget.service
                      .pollUntilSettled(order.orderNo, expireAt: order.expireAt);
                  if (settled.status.isSuccess) {
                    await _load();
                    widget.onBalanceChanged?.call(settled.balance);
                    _toast('充值成功');
                  } else {
                    _toast('仍未查询到支付结果，请联系客服核对订单 ${order.orderNo}');
                  }
                } catch (_) {
                  _toast('查询失败，请稍后重试');
                }
              },
              child: const Text('重新查询'),
            ),
        ],
      ),
    );
  }

  String _prepareReasonText(String reason) {
    switch (reason) {
      case 'LIMIT_REACHED':
        return '该套餐今日购买次数已达上限';
      case 'RISK_BLOCK':
        return '当前账号暂时无法充值，请联系客服';
      case 'METHOD_UNAVAILABLE':
        return '当前金额不支持该支付方式';
      case 'NEED_CAPTCHA':
        return '请先完成人机验证';
      default:
        return '暂时无法下单，请稍后重试';
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('金币充值'),
        actions: [
          TextButton(
            onPressed: () {
              // TODO: 跳转 coin_records_page.dart（金币流水）
            },
            child: const Text('金币记录'),
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _load,
            child: _buildBody(scheme),
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(_busyText, style: const TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(ColorScheme scheme) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ListView(
        children: [
          const SizedBox(height: 120),
          Center(child: Text(_error!, textAlign: TextAlign.center)),
          const SizedBox(height: 16),
          Center(child: FilledButton(onPressed: _load, child: const Text('重试'))),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _BalanceCard(balance: _balance, scheme: scheme),
        const SizedBox(height: 20),
        Text('选择充值金额', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _packages.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
          ),
          itemBuilder: (_, i) => _PackageCard(
            package: _packages[i],
            onTap: _busy ? null : () => _onPackageTap(_packages[i]),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          '充值即视为同意《充值协议》。金币仅用于站内消费，不支持提现。'
          '支付由持牌机构完成，本站不保存你的银行卡信息。',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.outline),
        ),
      ],
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance, required this.scheme});

  final int balance;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [scheme.primary.withOpacity(0.85), scheme.primary.withOpacity(0.55)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.toll, color: Colors.white, size: 32),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('金币余额', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 4),
              Text(
                '$balance',
                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.package, required this.onTap});

  final CoinPackage package;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: scheme.surfaceContainerHighest.withOpacity(0.5),
          border: Border.all(color: package.hot ? scheme.primary : Colors.transparent, width: 1.4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${package.coinAmount}',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: scheme.onSurface),
                ),
                const SizedBox(width: 4),
                Text('金币', style: TextStyle(color: scheme.outline, fontSize: 12)),
                const Spacer(),
                if (package.hot)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('热销', style: TextStyle(color: Colors.white, fontSize: 10)),
                  ),
              ],
            ),
            if (package.bonusCoin > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '赠 ${package.bonusCoin} 金币',
                  style: TextStyle(color: scheme.primary, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            if (package.alipayBonusCoin > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '支付宝再送 ${package.alipayBonusCoin}',
                  style: TextStyle(color: Colors.orange.shade700, fontSize: 11),
                ),
              ),
            const Spacer(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(package.priceLabel, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                if (package.hasDiscount) ...[
                  const SizedBox(width: 6),
                  Text(
                    package.originalPriceLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.outline,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChannelSheet extends StatelessWidget {
  const _ChannelSheet({required this.package});

  final CoinPackage package;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(18)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: [
                  Text('选择支付方式', style: Theme.of(context).textTheme.titleMedium),
                  const Spacer(),
                  Text(package.priceLabel, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: scheme.primary)),
                ],
              ),
            ),
            for (final c in PayChannel.values)
              ListTile(
                leading: Icon(
                  switch (c) {
                    PayChannel.alipayH5 => Icons.account_balance_wallet_outlined,
                    PayChannel.wxpay => Icons.chat_bubble_outline,
                    PayChannel.unionpay => Icons.credit_card,
                  },
                ),
                title: Text(c.label),
                subtitle: c == PayChannel.alipayH5 && package.alipayBonusCoin > 0
                    ? Text('额外赠送 ${package.alipayBonusCoin} 金币')
                    : null,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, c),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
