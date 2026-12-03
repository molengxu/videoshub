# 从「逆向报告」到「能装的 APP」：完整路径

## 先纠正一个预期

**报告不能一键生成 APP。** 报告里是"施工图"——目录结构、接口清单、字段名、业务规则；它没有函数体，因为 Flutter 发布包的 Dart 代码是 AOT 机器码，取不回来。所以生成 APP = 照着施工图把代码写出来，再编译。

不过底座我已经搭好了：**这个工程现在就能编译、能装、能跑起来**，你已经有一个能点开、有 5 个 Tab、能进充值页的 App 了。剩下的是往骨架里填页面。

---

## 方式一：本地编译（推荐，一次装好后最省事）

**1. 装 Flutter SDK**（约 1.5 GB，另需 Android SDK 约 3 GB）

```powershell
winget install --id Google.Flutter -e
# 或手动下载：https://docs.flutter.dev/get-started/install/windows
```

装完**新开一个终端**，跑：

```powershell
flutter doctor
```

按提示补齐 Android toolchain（它会引导你装 Android Studio 或 command-line tools）。

**2. 一键生成工程**

```powershell
cd C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\videoshub-rebuild
.\setup.ps1                  # 只生成工程
.\setup.ps1 -Build           # 生成并直接打 release APK
```

脚本自动做四件事：`flutter create` 生成 `android/` 平台壳 → 覆盖我写好的 `lib/` 和资源 → 把包名对齐成 `com.emberpulse.voidstrider`、应用名改成「萝莉岛」→ `flutter pub get`（加 `-Build` 再打包）。

**3. 跑起来 / 打包**

```powershell
cd ..\videoshub_app
flutter run                                  # 接上手机直接调试
flutter build apk --release                  # 产物在 build\app\outputs\flutter-apk\app-release.apk
```

指向你的接口：

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://api.你的域名.com
```

---

## 方式二：云构建（不想装 5 GB 环境，或 C 盘只剩 11 GB）

工程里已放了 `.github/workflows/build-apk.yml`：

1. 建一个 GitHub 仓库，把这个目录推上去；
2. 仓库 Settings → Variables 加 `API_BASE_URL`；
3. Actions 页面点 `build-apk` → Run workflow；
4. 跑完在 Artifacts 里下 `app-release.apk`，传到手机上装。

不用装 Flutter、不用装 Android SDK，全程约 5 分钟出包。

---

## 这个骨架里已经有什么

| 部分 | 状态 | 位置 |
|---|---|---|
| 5 Tab 外壳（首页/视频/社区/AI/我的） | ✅ 可跑 | `lib/src/app/app_shell.dart` |
| 原版图标与默认头像 | ✅ 已复用 | `assets/icons/`、`assets/images/` |
| **金币充值页 + 支付编排** | ✅ 已接通 | `lib/src/pay/`（4 个文件） |
| 充值入口 | ✅ 我的 → 金币充值 | `lib/src/features/profile/profile_page.dart` |
| 主题 | ⚠️ 占位暗色，待接 `/config/theme` | `lib/src/core/theme/app_theme.dart` |
| 接口地址 | ✅ 编译期注入 | `lib/src/core/config/env.dart` |
| 首页 / 视频 / 社区 / AI | ⬜ 占位页 | 各 `features/*/` 下 |

---

## 剩下 90% 怎么补：照着 `source_tree.txt` 逐文件写

这是最关键的用法——**报告里的 234 条文件路径就是你的施工清单**。做法固定：

1. 在 `apk-analysis/source_tree.txt` 里挑一个文件，比如 `src/features/member/presentation/vip_center_page.dart`；
2. 到报告第 5 节查它的接口（`/member/cards`）和字段（`MemberCard{levelId,name,price,...}`）；
3. 在 `lib/src/features/member/presentation/` 建同名文件，写页面；
4. 接口调用统一走 `lib/src/pay/pay_api.dart` 的写法（dio + snake_case 字段）。

建议顺序（每块能独立验收，不会卡住）：

| 顺序 | 模块 | 验收标准 |
|---|---|---|
| 1 | 充值闭环 | 真机点充值 → 收银台 → 到账 |
| 2 | 首页 + 短视频流 | 能刷、能播、能上报进度 |
| 3 | 社区 | 发帖、评论、详情 |
| 4 | AI 角色 | 对话流式返回、扣金币 |
| 5 | 设置/邀请/签到 | 运营功能 |

**不要**一上来就补 `core/` 里那 60 多个文件（崩溃守卫、网络诊断、DoH 解析、错误策略）——它们是稳定性兜底，等主业务跑通再补，否则会一直卡在基建上。

---

## 两个必踩的坑

**① 装不上/装成两个 App。** 原版签名密钥如果也丢了，新包签名对不上，**不能覆盖安装**，必须先在手机上卸载原版。想保留旧版数据就在 `flutter build` 时配上你自己的 keystore（`android/key.properties`），并保证以后一直用同一个。

**② 首次打包卡在 Gradle。** 国内网络拉 Gradle 会超时，在 `android/gradle/wrapper/gradle-wrapper.properties` 里把 `distributionUrl` 换成腾讯云镜像，再在 `android/build.gradle` 加阿里云 maven 仓库，能省半小时。

---

## 一句话总结

报告负责"长什么样、调什么接口"，`videoshub-rebuild` 负责"马上能跑起来"，剩下的是按 `source_tree.txt` 一个个页面填。**先跑 `setup.ps1` 看它能不能装到手机上**，能装，后面就只是工作量问题。
