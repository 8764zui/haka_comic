# 鸿蒙 Flutter 构建环境（仅供本仓库使用，不修改系统环境变量）
# 用法： . .\script\ohos-env.ps1
# 依据：https://gitcode.com/openharmony-tpc/flutter_samples/blob/master/docs/ohos/getting-started/flutter-oh-env-setup.md
#       本机只有 HarmonyOS Command Line Tools（没有 DevEco Studio），路径按 CLT 目录结构换算

param(
  [string]$FlutterDir = '.tooling\flutter-3.50'
)

$Root = Split-Path -Parent $PSScriptRoot
$CltRoot = 'C:\Users\Weeee\HarmonyOS-SDK\command-line-tools'

# 默认 3.44.9（.tooling\flutter）；切换 3.50：
#   . .\script\ohos-env.ps1 -FlutterDir .tooling\flutter-3.50
$env:FLUTTER_HOME = Join-Path $Root $FlutterDir
$env:DEVECO_SDK_HOME = Join-Path $CltRoot 'sdk'
$env:PUB_CACHE = Join-Path $Root '.tooling\pub-cache'
$env:JAVA_HOME = 'C:\Users\Weeee\AppData\Local\jdk-21.0.12.1+1'

# 本机沙箱不允许往用户目录（%LOCALAPPDATA%\Pub、%TEMP%）写东西，
# dart/flutter 因此报 errno 5，这里把缓存和临时目录都改到项目内
$tmp = Join-Path $Root '.tooling\tmp'
$cache = Join-Path $Root '.tooling\cache'
$appdata = Join-Path $Root '.tooling\appdata'
$localappdata = Join-Path $Root '.tooling\localappdata'
New-Item -ItemType Directory -Force -Path $tmp, $cache, $appdata, $localappdata, $env:PUB_CACHE, (Join-Path $Root '.tooling\logs') | Out-Null
$env:TEMP = $tmp
$env:TMP = $tmp
$env:XDG_CACHE_HOME = $cache
# flutter_tools 把 .flutter_tool_state / .flutter_settings 写到 %APPDATA%（config.dart:191），
# analysis server 把状态写到 %LOCALAPPDATA%\.dartServer；子进程写用户目录会被拒（errno 5），
# 所以这两个都指到项目内
$env:APPDATA = $appdata
$env:LOCALAPPDATA = $localappdata
# hvigor 把工程缓存写到 ~/.hvigor/project_caches（node 用 USERPROFILE 取家目录），
# 同样会被沙箱拒绝（EPERM mkdir），这里把家目录也指到项目内
$projHome = Join-Path $Root '.tooling\home'
New-Item -ItemType Directory -Force -Path $projHome | Out-Null
$env:USERPROFILE = $projHome
$env:HOME = $projHome

# 引擎/框架产物走标准国内镜像（verified: engine_stamp.json 在该镜像 200，ohos OBS 404）；
# 鸿蒙专用引擎（@ohos/flutter_ohos har）不走这里，由 hvigor/ohpm 从鸿蒙仓库拉
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
$env:FLUTTER_GIT_URL = 'https://atomgit.com/CPF-Flutter/flutter_flutter.git'

$env:PATH = (@(
    (Join-Path $env:FLUTTER_HOME 'bin')
    (Join-Path $CltRoot 'bin')                                  # hvigorw / ohpm
    (Join-Path $CltRoot 'tool\node')                            # node
    (Join-Path $CltRoot 'sdk\default\openharmony\toolchains')   # hdc
    (Join-Path $env:JAVA_HOME 'bin')                            # java
  ) -join ';') + ';' + $env:PATH

# 本机走 127.0.0.1:7890 代理；直连 github.com 时 schannel 会握手失败，
# 但国内镜像与华为 OBS 走本地代理会报 TLS HandshakeException，必须加入 NO_PROXY
if (Test-NetConnection -ComputerName 127.0.0.1 -Port 7890 -InformationLevel Quiet -WarningAction SilentlyContinue) {
  $env:HTTP_PROXY = 'http://127.0.0.1:7890'
  $env:HTTPS_PROXY = 'http://127.0.0.1:7890'
  $noProxyList = 'localhost,127.0.0.1,gitcode.com,atomgit.com,pub.flutter-io.cn,storage.flutter-io.cn,ohpm.openharmony.cn,flutter-ohos.obs.cn-south-1.myhuaweicloud.com,.myhuaweicloud.com,.huawei.com,.huaweicloud.com'
  $env:NO_PROXY = $noProxyList
  $env:no_proxy = $noProxyList
  Write-Host "HTTP(S)_PROXY      = http://127.0.0.1:7890"
}

# flutter_packages 里有些路径超过 Windows 260 字符上限，且 gitcode/atomgit 用 schannel 易握手失败；
# 用 git 的 env 配置只影响当前会话，不改全局 .gitconfig
$env:GIT_CONFIG_COUNT = '2'
$env:GIT_CONFIG_KEY_0 = 'core.longpaths'
$env:GIT_CONFIG_VALUE_0 = 'true'
$env:GIT_CONFIG_KEY_1 = 'http.sslBackend'
$env:GIT_CONFIG_VALUE_1 = 'openssl'
# flutter_packages 里带了 git-lfs 的示例视频，pub 拉依赖时不需要，跳过 smudge 否则报错
$env:GIT_LFS_SKIP_SMUDGE = '1'

Write-Host "FLUTTER_HOME      = $env:FLUTTER_HOME"
Write-Host "DEVECO_SDK_HOME   = $env:DEVECO_SDK_HOME"
Write-Host "PUB_CACHE         = $env:PUB_CACHE"
Write-Host "STORAGE_BASE_URL  = $env:FLUTTER_STORAGE_BASE_URL"
