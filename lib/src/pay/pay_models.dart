import 'dart:async';

/// 支付渠道。wire 值与 APK 中原版一致：alipay_h5 / wxpay / unionpay
enum PayChannel {
  alipayH5('alipay_h5', '支付宝'),
  wxpay('wxpay', '微信支付'),
  unionpay('unionpay', '云闪付');

  const PayChannel(this.wire, this.label);
  final String wire;
  final String label;

  static PayChannel? fromWire(String? value) {
    for (final c in PayChannel.values) {
      if (c.wire == value) return c;
    }
    return null;
  }
}

enum OrderStatus {
  pending,
  paid,
  closed,
  failed,
  refunded;

  static OrderStatus parse(String? s) {
    switch (s) {
      case 'paid':
        return OrderStatus.paid;
      case 'closed':
        return OrderStatus.closed;
      case 'failed':
        return OrderStatus.failed;
      case 'refunded':
        return OrderStatus.refunded;
      default:
        return OrderStatus.pending;
    }
  }

  bool get isSettled => this != OrderStatus.pending;
  bool get isSuccess => this == OrderStatus.paid;
}

/// 金币套餐
class CoinPackage {
  const CoinPackage({
    required this.packageId,
    required this.productId,
    required this.coinAmount,
    required this.bonusCoin,
    required this.priceCents,
    required this.originalPriceCents,
    this.alipayBonusCoin = 0,
    this.alipayGiftCents = 0,
    this.subject = '',
    this.hot = false,
  });

  final String packageId;
  final String productId;

  /// 基础到账金币
  final int coinAmount;

  /// 额外赠送金币（原版 UI 上以"赠 N"角标展示）
  final int bonusCoin;

  /// 实付金额，单位分
  final int priceCents;
  final int originalPriceCents;

  /// 仅支付宝渠道生效的额外赠送 / 立减
  final int alipayBonusCoin;
  final int alipayGiftCents;

  final String subject;
  final bool hot;

  int totalCoinFor(PayChannel channel) =>
      coinAmount + bonusCoin + (channel == PayChannel.alipayH5 ? alipayBonusCoin : 0);

  /// 金额展示：整数不带小数
  String get priceLabel => formatCents(priceCents);

  String get originalPriceLabel => formatCents(originalPriceCents);

  bool get hasDiscount => originalPriceCents > priceCents;

  factory CoinPackage.fromJson(Map<String, dynamic> j) => CoinPackage(
        packageId: (j['package_id'] ?? j['packageId'] ?? '').toString(),
        productId: (j['product_id'] ?? j['productId'] ?? '').toString(),
        coinAmount: _int(j['coin_amount'] ?? j['coinAmount']),
        bonusCoin: _int(j['bonus_coin'] ?? j['bonusCoin']),
        priceCents: _int(j['price_cents'] ?? j['priceCents']),
        originalPriceCents: _int(j['original_price_cents'] ?? j['originalPriceCents']),
        alipayBonusCoin: _int(j['alipay_bonus_coin'] ?? j['alipayBonusCoin']),
        alipayGiftCents: _int(j['alipay_gift_cents'] ?? j['alipayGiftCents']),
        subject: (j['subject'] ?? '').toString(),
        hot: j['hot'] == true,
      );
}

/// 可用支付方式（由 /coin/order/prepare 下发，客户端不写死）
class PayMethod {
  const PayMethod({
    required this.id,
    required this.label,
    required this.available,
    this.recommend = false,
    this.minAmountCents = 0,
    this.unavailableReason = '',
  });

  final String id;
  final String label;
  final bool available;
  final bool recommend;
  final int minAmountCents;
  final String unavailableReason;

  PayChannel? get channel => PayChannel.fromWire(id);

  bool availableFor(int amountCents) => available && amountCents >= minAmountCents;

  factory PayMethod.fromJson(Map<String, dynamic> j) => PayMethod(
        id: (j['id'] ?? '').toString(),
        label: (j['label'] ?? '').toString(),
        available: j['available'] == true,
        recommend: j['recommend'] == true,
        minAmountCents: _int(j['min_amount_cents'] ?? j['minAmountCents']),
        unavailableReason: (j['unavailable_reason'] ?? '').toString(),
      );
}

/// 下单前二次确认弹窗配置（原版 PaymentOrderConfirmConfig，由服务端下发）
class PaymentOrderConfirmConfig {
  const PaymentOrderConfirmConfig({
    required this.enabled,
    this.title = '确认支付',
    this.body = '',
    this.confirmText = '继续',
    this.cancelText = '取消',
    this.requireCaptcha = false,
  });

  final bool enabled;
  final String title;
  final String body;
  final String confirmText;
  final String cancelText;
  final bool requireCaptcha;

  factory PaymentOrderConfirmConfig.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const PaymentOrderConfirmConfig(enabled: false);
    return PaymentOrderConfirmConfig(
      enabled: j['enabled'] == true,
      title: (j['title'] ?? '确认支付').toString(),
      body: (j['body'] ?? '').toString(),
      confirmText: (j['confirm_text'] ?? '继续').toString(),
      cancelText: (j['cancel_text'] ?? '取消').toString(),
      requireCaptcha: j['require_captcha'] == true,
    );
  }
}

class PrepareResult {
  const PrepareResult({
    required this.ok,
    this.reason = '',
    this.methods = const [],
    this.confirm = const PaymentOrderConfirmConfig(enabled: false),
  });

  final bool ok;
  final String reason;
  final List<PayMethod> methods;
  final PaymentOrderConfirmConfig confirm;

  List<PayMethod> methodsFor(int amountCents) =>
      methods.where((m) => m.availableFor(amountCents)).toList();

  factory PrepareResult.fromJson(Map<String, dynamic> j) => PrepareResult(
        ok: j['ok'] == true,
        reason: (j['reason'] ?? '').toString(),
        methods: ((j['methods'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PayMethod.fromJson)
            .toList(),
        confirm: PaymentOrderConfirmConfig.fromJson(
          j['confirm'] is Map<String, dynamic> ? j['confirm'] as Map<String, dynamic> : null,
        ),
      );
}

/// 建单结果
class CreatedOrder {
  const CreatedOrder({
    required this.orderNo,
    required this.cashierUrl,
    required this.expireAt,
    required this.channel,
    required this.amountCents,
  });

  final String orderNo;

  /// H5 收银台地址，直接交给 WebView 打开
  final String cashierUrl;

  /// unix 秒，超时后订单关闭
  final int expireAt;
  final String channel;
  final int amountCents;

  bool get isExpired =>
      expireAt > 0 && DateTime.now().millisecondsSinceEpoch ~/ 1000 >= expireAt;

  factory CreatedOrder.fromJson(Map<String, dynamic> j) => CreatedOrder(
        orderNo: (j['order_no'] ?? j['orderNo'] ?? '').toString(),
        cashierUrl: (j['cashier_url'] ?? j['cashierUrl'] ?? '').toString(),
        expireAt: _int(j['expire_at'] ?? j['expireAt']),
        channel: (j['channel'] ?? '').toString(),
        amountCents: _int(j['amount_cents'] ?? j['amountCents']),
      );
}

class OrderStatusResult {
  const OrderStatusResult({
    required this.orderNo,
    required this.status,
    this.paidAt = 0,
    this.coinAmount = 0,
    this.balance = 0,
  });

  final String orderNo;
  final OrderStatus status;
  final int paidAt;
  final int coinAmount;
  final int balance;

  factory OrderStatusResult.fromJson(Map<String, dynamic> j) => OrderStatusResult(
        orderNo: (j['order_no'] ?? j['orderNo'] ?? '').toString(),
        status: OrderStatus.parse((j['status'] ?? 'pending').toString()),
        paidAt: _int(j['paid_at'] ?? j['paidAt']),
        coinAmount: _int(j['coin_amount'] ?? j['coinAmount']),
        balance: _int(j['balance'] ?? 0),
      );
}

/// 统一的业务异常：服务端返回非 200 或 ok=false 时抛出，UI 直接展示 message
class PayException implements Exception {
  PayException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'PayException($code): $message';
}

// ---------- 工具 ----------

int _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

/// 分 → 展示金额，去掉多余的 .00
String formatCents(int cents) {
  if (cents % 100 == 0) return '¥${cents ~/ 100}';
  return '¥${(cents / 100).toStringAsFixed(2)}';
}
