/// 编译期可覆盖的接口地址：
/// flutter build apk --release --dart-define=API_BASE_URL=https://api.你的域名.com
class Env {
  const Env._();

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.example.com',
  );

  /// 联调期固定设备号；正式版应取原生设备标识并做迁移（原版有 /auth/migrate-device-id）
  static const deviceId = String.fromEnvironment('DEVICE_ID', defaultValue: 'dev-local-1');
}
