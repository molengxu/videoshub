# 一键生成可编译的 Flutter 工程：先 flutter create 生成平台壳，再把重建的 lib/ 与资源覆盖进去
# 用法：
#   .\setup.ps1                 # 只生成工程
#   .\setup.ps1 -Build          # 生成并直接打 release APK
#   .\setup.ps1 -Target D:\app  # 指定输出目录
param(
    [string]$Target = (Join-Path $PSScriptRoot '..\videoshub_app'),
    [switch]$Build
)

$ErrorActionPreference = 'Stop'
$Src = $PSScriptRoot

# ---- 1. 环境检查 ----
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    Write-Host "未检测到 flutter。先安装 Flutter SDK（约 1.5GB）：" -ForegroundColor Yellow
    Write-Host "  https://docs.flutter.dev/get-started/install/windows"
    Write-Host "  装完后新开一个终端执行 flutter doctor，再回来跑本脚本。"
    exit 1
}
Write-Host "flutter: $((Get-Command flutter).Source)"

# ---- 2. 生成平台壳（android/ 目录、gradle、manifest）----
if (Test-Path $Target) {
    Write-Host "目标目录已存在，跳过 create：$Target" -ForegroundColor DarkGray
} else {
    Write-Host "生成工程：$Target"
    flutter create --org com.emberpulse --project-name videos_hub_flutter --platforms=android $Target | Out-Null
}

# ---- 3. 覆盖重建的代码与资源 ----
Copy-Item -Path (Join-Path $Src 'lib\*') -Destination (Join-Path $Target 'lib') -Recurse -Force
Copy-Item -Path (Join-Path $Src 'assets') -Destination $Target -Recurse -Force
Copy-Item -Path (Join-Path $Src 'pubspec.yaml') -Destination (Join-Path $Target 'pubspec.yaml') -Force
Write-Host "已覆盖 lib/、assets/、pubspec.yaml"

# ---- 4. 包名对齐原版 + 应用名改中文 ----
$appId = 'com.emberpulse.voidstrider'
foreach ($f in @('android\app\build.gradle.kts', 'android\app\build.gradle')) {
    $p = Join-Path $Target $f
    if (Test-Path $p) {
        (Get-Content $p -Raw) `
            -replace 'com\.emberpulse\.videos_hub_flutter', $appId |
            Set-Content $p -Encoding UTF8
        Write-Host "已改包名 -> $appId ($f)"
    }
}
$mf = Join-Path $Target 'android\app\src\main\AndroidManifest.xml'
if (Test-Path $mf) {
    (Get-Content $mf -Raw) -replace 'android:label="videos_hub_flutter"', 'android:label="萝莉岛"' |
        Set-Content $mf -Encoding UTF8
    Write-Host '已改应用名 -> 萝莉岛'
}

# ---- 5. 拉依赖 & 编译 ----
Push-Location $Target
try {
    flutter pub get
    if ($Build) {
        Write-Host '开始打包 release APK（首次会下载 gradle，约 5-15 分钟）'
        flutter build apk --release
        Write-Host "产物：$Target\build\app\outputs\flutter-apk\app-release.apk" -ForegroundColor Green
    } else {
        Write-Host "下一步：cd `"$Target`" ; flutter run  或  flutter build apk --release" -ForegroundColor Green
    }
} finally {
    Pop-Location
}
