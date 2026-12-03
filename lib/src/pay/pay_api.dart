import 'package:dio/dio.dart';
import 'pay_models.dart';

/// 充值/会员接口层。
///
/// 说明：原版走 protobuf over HTTP（`proto_transport.dart`），这里用 JSON 承载同名
/// 下划线字段，便于先跑通链路。若要保持 protobuf，只需把 body 换成
/// `XxxRequest().writeToBuffer()`、把响应换成 `XxxResponse.fromBuffer(...)`，
/// 其余调用点一行不用改（见 recharge-kit/proto/videos_hub_member.proto）。
class PayApi {
  PayApi({required Dio dio, required String baseUrl})
      : _dio = dio,
        _baseUrl = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;

  final Dio _dio;
  final String _baseUrl;

  /// 与 /bootstrap 下发的接口前缀保持一致
  String get _api => '$_baseUrl/api/v1';

  Future<Map<String, dynamic>> _json(Future<Response<dynamic>> call) async {
    try {
      final res = await call;
      final data = res.data;
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      throw PayException('BAD_RESPONSE', '服务返回格式异常');
    } on DioException catch (e) {
      final status = e.response?.statusCode ?? 0;
      final body = e.response?.data;
      String msg = '网络异常，请稍后重试';
      String code = 'NETWORK';
      if (body is Map) {
        msg = (body['message'] ?? body['msg'] ?? msg).toString();
        code = (body['code'] ?? code).toString();
      }
      if (status == 401) {
        code = 'UNAUTHORIZED';
        msg = '登录已失效，请重新登录';
      }
      throw PayException(code, msg);
    }
  }

  // ---------- 金币 ----------

  /// GET /coin/packages
  Future<({List<CoinPackage> packages, int balance})> getCoinPackages() async {
    final j = await _json(_dio.get('$_api/coin/packages'));
    final list = ((j['packages'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => CoinPackage.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return (packages: list, balance: _asInt(j['balance']));
  }

  /// POST /coin/order/prepare
  Future<PrepareResult> prepareCoinOrder({
    required String packageId,
    required PayChannel channel,
    required String platform,
  }) async {
    final j = await _json(_dio.post('$_api/coin/order/prepare', data: {
      'package_id': packageId,
      'channel': channel.wire,
      'client_platform': platform,
    }));
    return PrepareResult.fromJson(j);
  }

  /// POST /coin/order  —— 金额以服务端为准，客户端不传价格
  Future<CreatedOrder> createCoinOrder({
    required String packageId,
    required PayChannel channel,
    required String deviceId,
  }) async {
    final j = await _json(_dio.post('$_api/coin/order', data: {
      'package_id': packageId,
      'channel': channel.wire,
      'device_id': deviceId,
    }));
    return CreatedOrder.fromJson(j);
  }

  /// GET /coin/order/status
  Future<OrderStatusResult> getOrderStatus(String orderNo) async {
    final j = await _json(_dio.get('$_api/coin/order/status', queryParameters: {'order_no': orderNo}));
    return OrderStatusResult.fromJson(j);
  }

  /// POST /payment/cashier/events （埋点，失败不影响主流程）
  Future<void> reportCashierEvent({
    required String orderNo,
    required String event,
    String? detail,
  }) async {
    try {
      await _dio.post('$_api/payment/cashier/events', data: {
        'order_no': orderNo,
        'event': event,
        if (detail != null) 'detail': detail,
      });
    } catch (_) {
      // 埋点失败静默
    }
  }

  // ---------- 会员 ----------

  /// GET /member/cards
  Future<List<Map<String, dynamic>>> getMemberCards() async {
    final j = await _json(_dio.get('$_api/member/cards'));
    return ((j['cards'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// POST /member/order
  Future<CreatedOrder> createMemberOrder({
    required String levelId,
    required PayChannel channel,
    required String deviceId,
  }) async {
    final j = await _json(_dio.post('$_api/member/order', data: {
      'level_id': levelId,
      'channel': channel.wire,
      'device_id': deviceId,
    }));
    return CreatedOrder.fromJson(j);
  }

  /// POST /member/order/relaunch —— 从收银台返回但未支付时复用它，不要重新建单
  Future<CreatedOrder> relaunchMemberOrder(String orderNo) async {
    final j = await _json(_dio.post('$_api/member/order/relaunch', data: {'order_no': orderNo}));
    return CreatedOrder.fromJson(j);
  }

  /// POST /member/order/cancel
  Future<void> cancelOrder(String orderNo) async {
    await _json(_dio.post('$_api/member/order/cancel', data: {'order_no': orderNo}));
  }
}

int _asInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}
