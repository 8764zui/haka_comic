# 重新应用 .tooling\pub-cache 中的 OHOS 适配补丁（幂等，每次升级依赖或重跑 pub get 后可执行）
# 1) material_ui / cupertino_ui 补齐 TargetPlatform.ohos 穷举分支
# 2) sqlite3 / sqlite3_connection_pool 的 hook/build.dart 优先使用 .tooling/native-libs/<arch>/
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$hosted = Join-Path $root '.tooling\pub-cache\hosted\pub.flutter-io.cn'

if (-not (Test-Path $hosted)) {
  throw "找不到 pub-cache 目录: $hosted"
}

# 1) Patch material_ui-* and cupertino_ui-* for TargetPlatform.ohos
$uiDirs = @(
  Get-ChildItem -Path $hosted -Directory -Filter 'material_ui-*'
  Get-ChildItem -Path $hosted -Directory -Filter 'cupertino_ui-*'
)
$uiFiles = 0
foreach ($pkg in $uiDirs) {
  $libDir = Join-Path $pkg.FullName 'lib'
  if (-not (Test-Path $libDir)) { continue }
  Get-ChildItem -Path $libDir -Recurse -Filter *.dart | ForEach-Object {
    $raw = [System.IO.File]::ReadAllText($_.FullName)
    if ($raw -notmatch 'TargetPlatform\.android' -or $raw -match 'TargetPlatform\.ohos') { return }
    $u = [regex]::Replace($raw, '(?m)^([ \t]*)case TargetPlatform\.android:', '$1case TargetPlatform.android:' + "`n" + '$1case TargetPlatform.ohos:')
    $u = $u -replace 'TargetPlatform\.android \|\|', 'TargetPlatform.android || TargetPlatform.ohos ||'
    $u = $u -replace 'TargetPlatform\.android =>', 'TargetPlatform.android || TargetPlatform.ohos =>'
    if ($u -ne $raw) {
      [System.IO.File]::WriteAllText($_.FullName, $u, [System.Text.UTF8Encoding]::new($false))
      $uiFiles++
    }
  }
}
Write-Host "[patch] material_ui / cupertino_ui: updated $uiFiles file(s)"

# 2) Check sqlite3 & sqlite3_connection_pool hook patches
foreach ($pkgName in @('sqlite3', 'sqlite3_connection_pool')) {
  $latest = Get-ChildItem -Path $hosted -Directory -Filter "$pkgName-*" | Sort-Object Name | Select-Object -Last 1
  if (-not $latest) { continue }
  $hook = Join-Path $latest.FullName 'hook\build.dart'
  if (-not (Test-Path $hook)) { continue }
  $text = [System.IO.File]::ReadAllText($hook)
  if ($text -match '_localOhosPrebuilt') {
    Write-Host "[patch] $($latest.Name)/hook/build.dart: already patched"
  } else {
    Write-Warning "[patch] $($latest.Name)/hook/build.dart 尚未打 _localOhosPrebuilt 补丁，请参考 PORTING_NOTES.md 同步更新"
  }
}
