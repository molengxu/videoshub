import 'dart:async';

import 'pay_api.dart';
import 'pay_models.dart';

/// 打开收银台。默认实现见 coin_recharge_page.dart（url_launcher 内置 WebView）。
/// 必须"在收银台关闭后才返回"，否则轮询会在用户还停留在支付页时白白超时。
typedef CashierLauncher = Future<void> Function(String cashierUrl);

enum RechargeState {
  /// 服务端已确认到账
  success,

  /// 未支付/超时/渠道处理中——订单仍然有效，可再次拉起
  pending,

  /// 用户主动关闭且未支付
  cancelled,

  /// 明确失败（渠道拒绝、订单关闭）
  failed,
}

class RechargeOutcome {
  const RechargeOutcome({
    required this.state,
    required this.message,
    this.order,
    this.status,
  });

  final RechargeState state;
  final String message;
  final CreatedOrder? order;
  final OrderStatusResult? status;

  bool get isSuccess => state == RechargeState.success;
}

class PayService {
  PayService({
    required this.api,
    this.pollInterval = const Duration(milliseconds: 1800),
    this.pollMaxInterval = const Duration(seconds: 5),
    this.pollTimeout = const Duration(seconds: 150),
  });

  final PayApi api;
  final Duration pollInterval;
  final Duration pollMaxInterval;
  final Duration pollTimeout;

  /// 完整充值流程：prepare → 建单 → 拉起收银台 → 轮询到账。
  ///
  /// [onConfirm] 由页面实现：服务端要求二次确认时先弹窗，用户取消则整单中止。
  Future<RechargeOutcome> rechargeCoin({
    required CoinPackage package,
    required PayChannel channel,
    required String deviceId,
    required CashierLauncher launchCashier,
    required String platform,
    Future<bool> Function(PaymentOrderConfirmConfig config)? onConfirm,

    /// 页面已经调用过 prepare（用于渲染渠道列表）时传入，避免重复请求
    PrepareResult? prepared,
  }) async {
    // 1) 预校验：限购、风控、渠道可用性、二次确认配置
    final pre = prepared ??
        await api.prepareCoinOrder(
          packageId: package.packageId,
          channel: channel,
          platform: platform,
        );
    if (!pre.ok) {
      throw PayException(pre.reason.isEmpty ? 'PREPARE_REJECTED' : pre.reason, _prepareMessage(pre.reason));
    }

    if (pre.confirm.enabled && onConfirm != null) {
      final agreed = await onConfirm(pre.confirm);
      if (!agreed) {
        return const RechargeOutcome(state: RechargeState.cancelled, message: '已取消支付');
      }
    }

    // 2) 建单（同一套餐重复点击由服务端幂等返回同一 orderNo）
    final order = await api.createCoinOrder(
      packageId: package.packageId,
      channel: channel,
      deviceId: deviceId,
    );
    if (order.orderNo.isEmpty || order.cashierUrl.isEmpty) {
      throw PayException('BAD_ORDER', '下单失败，请稍后重试');
    }

    // 3) 拉起收银台
    unawaited(api.reportCashierEvent(orderNo: order.orderNo, event: 'cashier_open', detail: channel.wire));
    await launchCashier(order.cashierUrl);
    unawaited(api.reportCashierEvent(orderNo: order.orderNo, event: 'cashier_return'));

    // 4) 轮询到账（回调可能比用户返回更快，也可能慢几秒；两端都要有）
    final settled = await pollUntilSettled(order.orderNo, expireAt: order.expireAt);

    switch (settled.status) {
      case OrderStatus.paid:
        return RechargeOutcome(
          state: RechargeState.success,
          message: '充值成功，已到账 ${settled.coinAmount} 金币',
          order: order,
          status: settled,
        );
      case OrderStatus.closed:
      case OrderStatus.failed:
        return RechargeOutcome(
          state: RechargeState.failed,
          message: '订单已关闭，未完成支付',
          order: order,
          status: settled,
        );
      case OrderStatus.refunded:
        return RechargeOutcome(
          state: RechargeState.failed,
          message: '订单已退款',
          order: order,
          status: settled,
        );
      case OrderStatus.pending:
        return RechargeOutcome(
          state: RechargeState.pending,
          message: '暂未查询到支付结果，如已付款请稍后在"金币记录"中查看',
          order: order,
          status: settled,
        );
    }
  }

  /// 会员开通走同一套收银台，只是建单接口不同
  Future<RechargeOutcome> purchaseMember({
    required String levelId,
    required PayChannel channel,
    required String deviceId,
    required CashierLauncher launchCashier,
  }) async {
    final order = await api.createMemberOrder(levelId: levelId, channel: channel, deviceId: deviceId);
    unawaited(api.reportCashierEvent(orderNo: order.orderNo, event: 'cashier_open', detail: channel.wire));
    await launchCashier(order.cashierUrl);
    unawaited(api.reportCashierEvent(orderNo: order.orderNo, event: 'cashier_return'));

    final settled = await pollUntilSettled(order.orderNo, expireAt: order.expireAt);
    if (settled.status.isSuccess) {
      return RechargeOutcome(state: RechargeState.success, message: '开通成功', order: order, status: settled);
    }
    return RechargeOutcome(
      state: settled.status == OrderStatus.pending ? RechargeState.pending : RechargeState.failed,
      message: settled.status == OrderStatus.pending ? '支付结果确认中' : '订单未完成',
      order: order,
      status: settled,
    );
  }

  /// 未支付订单再次拉起收银台（原版 relaunchMemberOrder 的等价逻辑）
  Future<RechargeOutcome> relaunch({
    required String orderNo,
    required CashierLauncher launchCashier,
  }) async {
    final order = await api.relaunchMemberOrder(orderNo);
    await launchCashier(order.cashierUrl);
    final settled = await pollUntilSettled(order.orderNo, expireAt: order.expireAt);
    if (settled.status.isSuccess) {
      return RechargeOutcome(state: RechargeState.success, message: '开通成功', order: order, status: settled);
    }
    return RechargeOutcome(
      state: settled.status == OrderStatus.pending ? RechargeState.pending : RechargeState.failed,
      message: '订单未完成',
      order: order,
      status: settled,
    );
  }

  /// 轮询直到订单结算或超时。网络抖动不算失败，继续轮询。
  Future<OrderStatusResult> pollUntilSettled(String orderNo, {int expireAt = 0}) async {
    final deadline = DateTime.now().add(pollTimeout);
    var interval = pollInterval;
    OrderStatusResult last = OrderStatusResult(orderNo: orderNo, status: OrderStatus.pending);

    while (DateTime.now().isBefore(deadline)) {
      if (expireAt > 0 && DateTime.now().millisecondsSinceEpoch ~/ 1000 > expireAt) break;
      try {
        last = await api.getOrderStatus(orderNo);
        if (last.status.isSettled) return last;
      } on PayException catch (e) {
        if (e.code == 'UNAUTHORIZED') rethrow;
        // 其它错误（超时/5xx）按网络抖动处理
      }
      await Future<void>.delayed(interval);
      // 退避：1.8s → 2.7s → 4s → 封顶 5s
      if (interval < pollMaxInterval) {
        interval = Duration(milliseconds: (interval.inMilliseconds * 1.5).round());
        if (interval > pollMaxInterval) interval = pollMaxInterval;
      }
    }
    return last;
  }

  String _prepareMessage(String reason) {
    switch (reason) {
      case 'LIMIT_REACHED':
        return '该套餐今日购买次数已达上限';
      case 'RISK_BLOCK':
        return '当前账号暂时无法充值，请联系客服';
      case 'METHOD_UNAVAILABLE':
        return '当前金额不支持该支付方式';
      case 'NEED_CAPTCHA':
        return '需要完成人机验证后再试';
      default:
        return '下单被拒绝，请稍后重试';
    }
  }
}
