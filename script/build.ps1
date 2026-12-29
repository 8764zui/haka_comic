# 通用构建脚本
# 用法： powershell -ExecutionPolicy Bypass -File script\build.ps1 -Platform ohos-arm64 -Mode release -Target lib/main.dart
#
# 关键点：不经过 `cmd /c flutter ...`，而是直接用 dart 跑 flutter_tools 快照。
# 原因：本机沙箱会给经过 cmd 的子进程重置 PATH，导致 flutter 工具找不到 npm/node/ohpm。
param(
    [ValidateSet('ohos-arm64', 'ohos-x64')]
    [string]$Platform = 'ohos-arm64',
    [ValidateSet('debug', 'release')]
    [string]$Mode = 'debug',
    [string]$Target = 'lib/main.dart',
    [string]$Out = '',
    [string]$FlutterDir = '.tooling\flutter-3.50',
    [switch]$Clean
)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
. (Join-Path $PSScriptRoot 'ohos-env.ps1') -FlutterDir $FlutterDir

$dart = Join-Path $env:FLUTTER_HOME 'bin\cache\dart-sdk\bin\dart.exe'
$snap = Join-Path $env:FLUTTER_HOME 'bin\cache\flutter_tools.snapshot'
if (-not (Test-Path $dart) -or -not (Test-Path $snap)) {
    Write-Host '[build] 找不到 flutter 工具快照，构建中止'
    exit 1
}
Write-Host ('[env] FLUTTER_HOME=' + $env:FLUTTER_HOME)

if ($Clean) {
    foreach ($p in @(
        'ohos\oh_modules', 'ohos\entry\oh_modules', 'ohos\.hvigor', 'ohos\entry\build',
        'ohos\entry\libs', 'build\ohos', 'build\native_assets',
        '.dart_tool\hooks_runner', '.dart_tool\flutter_build'
    )) {
        $full = Join-Path $root $p
        if (Test-Path $full) {
            cmd /c "rmdir /s /q `"$full`"" 2>$null
        }
    }
    # 同时清理 pub-cache 中 OHOS 插件残留的 oh_modules Junction，
    # 否则切换 Flutter SDK 版本后 ohpm 删除悬空 Junction 会死循环并 OOM。
    $gitCache = Join-Path $root '.tooling\pub-cache\git'
    if (Test-Path $gitCache) {
        Get-ChildItem -Path $gitCache -Directory -Filter 'flutter_packages-*' | ForEach-Object {
            Get-ChildItem -Path $_.FullName -Recurse -Directory -Filter '*_ohos' -ErrorAction SilentlyContinue | ForEach-Object {
                $modDir = Join-Path $_.FullName 'ohos\oh_modules'
                if (Test-Path $modDir) { cmd /c "rmdir /s /q `"$modDir`"" 2>$null }
            }
        }
    }
    $intModDir = Join-Path $env:FLUTTER_HOME 'packages\integration_test\ohos\oh_modules'
    if (Test-Path $intModDir) { cmd /c "rmdir /s /q `"$intModDir`"" 2>$null }
    Write-Host '[clean] 已清理 oh_modules / .hvigor / native_assets / 插件残留软链'
}

$log = Join-Path $root ".tooling\logs\build_${Platform}_${Mode}.log"
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
Write-Host "[build] mode=$Mode target-platform=$Platform target=$Target"

# 关键：构建失败时 entry/build 里还留着上一次的 HAP，旧脚本会把它当成本次产物复制出去，
# 结果"构建成功"其实是一个过期包（曾经把 x64 包冒充成 arm64 包）。所以先删掉旧产物，
# 再用"产物必须比本次开始时间新"做二次校验。
$hap = Join-Path $root 'ohos\entry\build\default\outputs\default\entry-default-unsigned.hap'
if (Test-Path $hap) { Remove-Item $hap -Force -ErrorAction SilentlyContinue }
$startedAt = Get-Date

$modeFlag = if ($Mode -eq 'release') { '--release' } else { '--debug' }
& $dart $snap build hap $modeFlag --target-platform $Platform --target $Target 2>&1 | Tee-Object -FilePath $log
$code = $LASTEXITCODE
Write-Host "[build] exit=$code（末尾提示配置签名属正常）"

if (-not (Test-Path $hap)) {
    Write-Host '[hap] 没有产物 —— 构建失败，检查上面日志'
    Get-Content $log -Tail 25 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host $_ }
    exit 1
}

$f = Get-Item $hap
if ($f.LastWriteTime -lt $startedAt) {
    Write-Host ("[hap] 产物时间戳 {0} 早于本次构建开始 {1} —— 判定为过期包，不采用" -f $f.LastWriteTime, $startedAt)
    exit 1
}
Write-Host ("[hap] {0}  {1:N1} MB  {2}" -f $f.Name, ($f.Length / 1MB), $f.LastWriteTime)

# 体检：HAP 里必须同时有 Flutter 引擎库和 Dart 产物（debug: kernel_blob.bin / release: libapp.so），否则装上去就是白屏
Add-Type -AssemblyName System.IO.Compression.FileSystem
$entries = $null
try {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($f.FullName)
    $entries = $zip.Entries | ForEach-Object { $_.FullName } | Where-Object { $_ -match 'libflutter\.so|libapp\.so|kernel_blob\.bin|modules\.abc|libsqlite3' }
    $zip.Dispose()
} catch {
    Write-Host ('[hap] 无法打开 HAP: ' + $_.Exception.Message)
}
if ($entries) {
    $entries | ForEach-Object { Write-Host "  $_" }
    $dartArtifact = if ($Mode -eq 'release') { 'libapp.so' } else { 'kernel_blob.bin' }
    foreach ($k in @('libflutter.so', $dartArtifact)) {
        if (-not ($entries -match [regex]::Escape($k))) { Write-Host "[hap] 缺少 $k —— 装上去会白屏" }
    }
}

# 注入 libx.so（sqlite3_connection_pool 的 __errno 兼容 shim，详见 PORTING_NOTES.md）
$abi = if ($Platform -eq 'ohos-arm64') { 'arm64' } else { 'x64' }
$libx = Join-Path $root ".tooling\native-libs\$abi\libx.so"
if (Test-Path $libx) {
    $entryName = if ($Platform -eq 'ohos-arm64') { 'libs/arm64-v8a/libx.so' } else { 'libs/x86_64/libx.so' }
    $zipUpdate = [System.IO.Compression.ZipFile]::Open($hap, 'Update')
    $existing = $zipUpdate.GetEntry($entryName)
    if ($existing) { $existing.Delete() }
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zipUpdate, $libx, $entryName) | Out-Null
    $zipUpdate.Dispose()
    Write-Host "[hap] 已注入 $entryName"
} else {
    Write-Host "[hap] 未找到 $libx，跳过 libx 注入"
}

if ($Out) {
    $dest = Join-Path $root $Out
    Copy-Item $hap $dest -Force
    Write-Host "[hap] 已另存 $dest"
}
