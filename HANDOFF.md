# 交接文档（HANDOFF）

> 写给下一位接手的人/agent。假设你**完全不知道**之前发生了什么，这份文档从零讲起。
> 最后更新：2026-12-02 14:00。仓库根目录另有 `PORTING_NOTES.md`（更细的过程记录）、`AGENTS.md`（原始任务书）。

---

## 0. 一句话现状

Flutter 应用 **haka_comic**（哔咔漫画第三方客户端）移植 HarmonyOS NEXT。**arm64 和 x86_64 两种 HAP 现在都能构建出来，签名、装机、启动全部验证通过，白屏根因已经找到并在代码里修掉了**（真机探针截图拿到了确凿证据）。

剩下的两件事：

1. **启动流程的修复还没在真机上验证过**（改完代码后没能重新构建 —— 见 §6，构建入口被运行环境卡住了，需要你在真实终端里跑一次）。
2. **数据库仍然是废的**：`sqlite3` / `sqlite3_connection_pool` 这两个包给 HAP 塞进去的是 **Linux/glibc 版 .so**（依赖 `libgcc_s.so.1`），鸿蒙是 musl，根本加载不了。修了启动容错只能让 App 不白屏，历史记录/收藏这些依赖 DB 的功能仍然不可用。**这是现在最有价值的一件事**（§7）。

---

## 0.5 接手第一句话（新 agent 直接照做）

如果你是刚被召唤来的 agent，用户只说了一句"继续这个项目"，那么请：

1. 先读本文件全文（不长）+ `AGENTS.md` 里的规则；**不要**再读 `PORTING_NOTES.md` 全文，只在需要细节时 grep。
2. 确认当前状态：`git log --oneline -3`、`hdc list targets`。
3. **立刻做的第一件事**：在真实终端（管理员）里跑一次 arm64 构建并装机截图，验证白屏修复是否生效：
   ```
   powershell -ExecutionPolicy Bypass -File C:\Users\Weeee\Projects\haka_comic\script\build.ps1 -Platform ohos-arm64 -Clean
   ```
   然后按 §4.3 签名 → 安装 → 启动 → 截图。**不要再要求用户点任何按钮。**
4. 截图不是白屏 → 阶段 2 收工，转 §7.2（编 ohos 版 sqlite 原生库）。
5. 截图还是白屏 → 用 `--target lib/main_probe.dart` 出诊断包，看 `_guard` 之后哪一步还抛。

---

## 1. 任务与规则（来自 AGENTS.md，是用户定的）

- 目标：产出能在鸿蒙手机上安装运行的 HAP。**仅个人使用**，不上架。保持 GPL-3.0、保留原作者版权。
- 分阶段：0 环境检查 → 1 依赖调研 → 2 最小可运行（**当前在这里，只差真机复验**）→ 3 核心界面（登录/分类列表/详情/阅读）→ 4 补功能（下载/本地导入/保存图片/生物识别）→ 5 交付（未签名 HAP + 构建文档 + GitHub Actions）。
- 阶段 2 验收：构建日志无错误 + 一张启动截图（要看到真实界面，不是白屏）。
- 工作规则（**必须遵守**）：
  1. 只在项目文件夹里工作。
  2. 装东西前先问。第三方工具用前读源码。
  3. **不碰账号密码/token**。需要登录后的页面，请用户手动登录。
  4. 截图只存本地（项目内 `.tooling/`），不提交。
  5. 小步提交，一步一提交。
  6. 汇报要区分「已验证」和「推测」。
  7. 同一个问题试 3 次不成，停下汇报，不要无限重试。
  8. 进度写进 `PORTING_NOTES.md`。
  9. **不要再让用户去点构建按钮** —— 用户明确说过不干了。构建必须由接手的人/agent 自己跑（§4.2 讲了怎么跑）。
  10. 注意上下文预算：不要一次性读整个日志文件（`build_x64o.log` 有 16 万字符），用 `grep -n` / `sed -n 'a,bp'` 取片段。

---

## 2. 本机环境坐标（都是实测）

| 东西 | 路径 / 版本 |
| :--- | :--- |
| 仓库 | `C:\Users\Weeee\Projects\haka_comic`（origin 仍指向上游 `raoxwup/haka_comic`，还没 fork） |
| HarmonyOS Command Line Tools | `C:\Users\Weeee\HarmonyOS-SDK\command-line-tools`（**没装 DevEco Studio**，只有 CLT） |
| SDK | `...\command-line-tools\sdk`，API 26（HarmonyOS 26.0.0 Release） |
| hdc | `...\sdk\default\openharmony\toolchains\hdc.exe`（3.2.0f） |
| hap-sign-tool.jar | `...\sdk\default\openharmony\toolchains\lib\hap-sign-tool.jar` |
| hvigor | 6.26.8，CLT 自带（`...\command-line-tools\hvigor`） |
| ohpm | 26.0.0.630（`...\command-line-tools\bin\ohpm.bat`，真身 `...\ohpm\bin\ohpm.bat`） |
| node（CLT 内置） | v24.14.1（`...\command-line-tools\tool\node\node.exe`），npm 11.11.0 |
| JDK | `C:\Users\Weeee\AppData\Local\jdk-21.0.12.1+1\bin\java.exe` |
| Flutter（鸿蒙版） | `.tooling\flutter`，`3.44.9+ohos-1.0.0`，Dart 3.12.2，engine `5a2a6a42cc` |
| 模拟器 | `...\command-line-tools\emulator\Emulator.exe`，实例名 `haka`，镜像 `HarmonyOS 7.0.0(26.0.0)`，**x86_64**（当前未启动） |
| 真机 | Mate 90（HLS-AL00），HarmonyOS 7.0.0.115 / API 26，**当前插着 USB，设备号 `<设备号>`** |

### 签名资产（用户的，放在项目外，**不要动、不要提交**）

`<签名材料目录>\`
- `official_ec.p12`（ECC keystore，alias `harmony`，密码 `<签名密码>`）
- `flclash-debug.cer`
- 调试 Profile（.p7b）：已复制到项目内 `.tooling/sign/haka_debug.p7b`（gitignore）
- AGC 侧：APP ID `com.raoxwup.hakacomic`，项目 `<AGC项目ID>`，APP ID 数字 `<APP ID数字>`，Profile 名 `haka_debug`，绑定设备 UDID 是**手机**的，有效期到 2027-10-20。

> 包名不能用 `com.github.raoxwup.haka_comic`（AGC 拒绝：下划线 + 敏感词），已改成 `com.raoxwup.hakacomic`。

---

## 3. 仓库状态

本地提交（作者 `haka-port <haka-port@local>`），在 `9f644a7 docs: 新增 HANDOFF.md` 之后又加了白屏修复和构建脚本（本文档这次一并提交，`git log` 自己看最新两条）。

关键改动（相对上游）：
- `pubspec.yaml`：`flutter: ">=3.44.8"`；`dependency_overrides` 把 `shared_preferences(+_ohos)`、`path_provider(+_ohos)` 指到 git 上的鸿蒙适配分支（`CPF-Flutter/flutter_packages`，ref `oh-3.44.9-release` / `br_path_provider-v2.1.5_ohos`）。
- `lib/startup_prepare.dart`：**本次的核心修复** —— 每一步初始化单独 `_guard`（try/catch），失败只记日志不阻断 `runApp`；`RustLib.init()` 同样容错。
- `lib/utils/common.dart`：新增 `isOhos = Platform.operatingSystem == 'ohos'`。
- `lib/main_probe.dart`：**诊断入口**（把启动每一步渲染到屏幕上），正常 `main.dart` 没被改坏。
- `script/build.ps1`：真正的构建入口（直连 dart 跑 flutter_tools 快照，见 §4.2）。
- `script/build-all.bat`：双击自提权，串行构建 arm64 + x64。
- `script/ohos-env.ps1`：会话级环境（已转成 **UTF-8 with BOM**，否则 Windows PowerShell 5.1 按 GBK 读会把中文注释后面的括号吃掉 → 解析失败）。
- `ohos/`：flutter create 生成；`AppScope/app.json5` 的 bundleName 是 `com.raoxwup.hakacomic`；`module.json5` 只有 `ohos.permission.INTERNET`。

---

## 4. 命令速查

### 4.1 环境（每个新 shell 先点一次）

```powershell
cd C:\Users\Weeee\Projects\haka_comic
. .\script\ohos-env.ps1
```

它只影响当前会话：设 `FLUTTER_HOME`/`DEVECO_SDK_HOME`/`PUB_CACHE`/`JAVA_HOME`，把 `TEMP/TMP/APPDATA/LOCALAPPDATA/USERPROFILE/HOME` 全指到项目内 `.tooling/`（**必须**，否则 errno 5 / EPERM），设国内镜像，有代理就设代理，PATH 里加 flutter/bin、CLT bin、node、toolchains、JDK。

### 4.2 构建（**只能在真实终端里跑**，原因见 §6.3）

```powershell
# 推荐：一条命令一个包，日志在 .tooling\logs\build_<platform>.log
powershell -ExecutionPolicy Bypass -File .\script\build.ps1 -Platform ohos-arm64 -Clean
powershell -ExecutionPolicy Bypass -File .\script\build.ps1 -Platform ohos-x64   -Clean
# 可选参数：-Target lib/main_probe.dart（出诊断包）、-Out .tooling\xxx.hap（另存）
```

- **必须用管理员终端**（ohpm 需要"创建符号链接"特权，普通令牌没有；开发者模式开关开着也不够，见 §6.4）。嫌麻烦就直接双击 `script\build-all.bat`，它会自己弹 UAC 然后两个包都编。
- 实测耗时：arm64 约 60 秒，x64 约 57 秒（依赖已就位的情况下）。
- 产物：`ohos\entry\build\default\outputs\default\entry-default-unsigned.hap`（约 135 MB）。
- 日志最后一行**一定是** `请通过DevEco Studio打开ohos工程后配置调试签名(...)`，会让 exit code = 1，**不是错误**。
- `build.ps1` 现在会做产物校验：构建前先删旧 HAP，构建后检查 HAP 时间戳是否晚于本次开始时间，不满足就判定失败。**这是修 bug**：之前的版本在构建失败时会把上一次的旧包当成果复制出去（曾经把一个 x64 包存成了 `out-arm64`）。

### 4.3 签名 + 安装 + 启动

```powershell
$sign = '<签名材料目录>'
$java = 'C:\Users\Weeee\AppData\Local\jdk-21.0.12.1+1\bin\java.exe'
$tool = 'C:\Users\Weeee\HarmonyOS-SDK\command-line-tools\sdk\default\openharmony\toolchains\lib\hap-sign-tool.jar'
& $java -jar $tool sign-app -mode localSign -keyAlias harmony -keyPwd '<签名密码>' `
  -appCertFile "$sign\flclash-debug.cer" -profileFile .tooling\sign\haka_debug.p7b `
  -inFile ohos\entry\build\default\outputs\default\entry-default-unsigned.hap `
  -outFile .tooling\sign\haka-signed.hap `
  -keystoreFile "$sign\official_ec.p12" -keystorePwd '<签名密码>' `
  -signAlg SHA256withECDSA -compatibleVersion 8

$hdc = 'C:\Users\Weeee\HarmonyOS-SDK\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
& $hdc -t <设备号> install -r .tooling\sign\haka-signed.hap
& $hdc -t <设备号> shell "aa force-stop com.raoxwup.hakacomic"
& $hdc -t <设备号> shell "aa start -a EntryAbility -b com.raoxwup.hakacomic"
```

- 必须用 **ECC** 的 `official_ec.p12`；RSA 的 `official.p12` 会报 `can't identify EC private key`。
- 手机走无线调试时：`hdc tconn <手机IP>:<端口>`（端口会变，锁屏会断）。现在插着 USB，直接用设备号。

### 4.4 截图 / 日志

```powershell
& $hdc -t <id> shell "snapshot_display -f /data/local/tmp/s.jpeg"
& $hdc -t <id> file recv /data/local/tmp/s.jpeg .tooling\shots\s.jpeg
& $hdc -t <id> shell "hilog -x" > .tooling\logs\hilog.txt
```

- 锁屏时 `aa start` 会报 `Error Code:10106102 ... screen is locked`，需要用户解锁。
- **Dart 的 `print` 在真机上进不了 hilog**（这次排查的最大障碍）。想看 Dart 侧信息，只能把文字渲染到屏幕上（`lib/main_probe.dart` 就是这么干的）。

### 4.5 模拟器

```powershell
$emu = 'C:\Users\Weeee\HarmonyOS-SDK\command-line-tools\emulator\Emulator.exe'
& $emu -start haka -noWindow          # 启动（阻塞，放后台）
& $emu -list -details                 # 看实例
& $emu -instance haka -screenshot -screenshotPath <已存在的目录>
& $emu -stop haka
```
启动后 `hdc list targets` 会多出 `127.0.0.1:5555`。x64 包现在能编出来了，这条路可用了（但 Profile 绑的是**手机** UDID，模拟器装不了签好名的包 —— 要么跑未签名/重签，要么继续用手机）。

---

## 5. 已验证的事实（都有证据）

| 结论 | 证据 |
| :--- | :--- |
| arm64 HAP 能构建 | 13:45 构建，产物 134,562,775 B，`.tooling\sign\probe-arm64-signed.hap` |
| **x86_64 HAP 也能构建了**（之前卡在 59 条 ArkTS 报错） | `.tooling\logs\build_ohos-x64.log`：`Running Hvigor task assembleHap... 57.0s`，0 条 ERROR；产物里 `libs/x86_64/libflutter.so` 41 MB |
| 签名链路可用 | 多次 `sign-app success` + `install bundle successfully` |
| 真机能装、能启动、进程常驻 | `aa start` 返回 `start ability successfully` |
| **白屏不是"卡住"，是 DB 初始化抛异常** | 真机探针截图 `.tooling\shots\probe1.jpeg` / `probe2.jpeg`（见 §6.1） |
| 塞进 HAP 的 sqlite .so 是 Linux/glibc 版 | 从 HAP 里解出来的 `libs/arm64-v8a/libsqlite3_connection_pool.so` 字符串里有 `libc.so.6`、`libgcc_s.so.1`（鸿蒙是 musl，没有这两个） |
| 之前"x64 必重编 shared_preferences_ohos 报 59 条 ArkTS 错"是**脏依赖导致的假象** | 依赖用真 ohpm 干净重装后，同一条构建命令 0 报错 |

---

## 6. 白屏根因、已做的修复、以及为什么我跑不了构建

### 6.1 根因（已验证）

真机跑 `lib/main_probe.dart` 编出来的诊断包，屏幕上逐行打出：

```
OK   AppConf.initialize (449ms)
OK   SetupConf.initialize (3ms)
OK   RustLib.init (5ms)
ERR  HistoryHelper: Couldn't resolve native function 'pkg_sqlite3_connection_pool_open'
     Failed to load 'libsqlite3_connection_pool.so'
     Error loading shared library libgcc_s.so.1
```

也就是说：启动流程**没有卡死**，是 `HistoryHelper().initialize()` 抛了异常。而原来的 `prepare()` 把这些初始化全塞在一个 `Future.wait` 里、外面没有 try/catch，一个抛异常整个 `prepare()` 就失败 → `main.dart` 里 `.then()` 的 `runApp()` 永远不执行 → **纯白屏，连崩溃都没有**。

### 6.2 已做的修复（代码已改，**还没在真机上复验**）

`lib/startup_prepare.dart`：每个初始化步骤包一层 `_guard(name, body)`，失败只 `Log.e` 不抛出；`RustLib.init()` 同样处理。效果预期：App 能正常进界面，DB 相关功能静默失效（历史记录空、收藏不可用）。

**注意这是"止血"，不是"治好"** —— 治本要 §7。

### 6.3 为什么 agent 自己跑不了构建（**接手的人必须知道**）

当前这个 agent 运行在沙箱里，**沙箱会给它派生的子进程重置 PATH**（我实测过：PowerShell 里 `$env:PATH` 加了 CLT 目录，`node.exe` 子进程看到的 PATH 却是原始值；`dart` 里 `Process.runSync('npm.cmd')` 直接 `ProcessException: 系统找不到指定的文件`，而给它**绝对路径**就成功）。后果链：

1. `flutter build hap` → `installHvigorPlugin` 要执行 `npm install` → 找不到 `npm`（CLT 自带的是 `npm.cmd`，Dart 又只认 `.exe`）；
2. 就算绕过 npm，`hvigor` 定位 `ohpm` 用的是 `hvigorw.js` 里 `path.resolve(__dirname, "../../ohpm/bin/ohpm.bat")` 的**绝对路径硬编码**，PATH shim 对它无效；
3. 而真 ohpm 在没有"创建符号链接"特权的令牌下会 100% CPU 空转（`SymlinkDir` 无脑重试）。

**结论：构建必须在"真实终端"里跑**（用户自己的 PowerShell / 有完整权限的 CLI agent），也就是 §4.2 那两条命令。我这边只负责改代码、读日志、签名、装机、截图。

已给 flutter_tools 打过一个小补丁（`.tooling/flutter/packages/flutter_tools/lib/src/ohos/hvigor_utils.dart` 约 209 行，`'npm'` → Windows 上 `'npm.cmd'`），并重建过快照（`.tooling/rebuild-snapshot.ps1`）。**`.tooling/flutter` 是 gitignore 的**，换机器/重装 SDK 后要重新打这个补丁再重建快照。补丁只解决"命令名对不上"，不解决 PATH 被重置。

### 6.4 提权这件事的真相

- 用户账户在管理员组，但**默认令牌没提权**（`whoami /groups` 里 Administrators 是"仅拒绝"），所以没有 `SeCreateSymbolicLinkPrivilege`。
- 用户把"开发人员模式"打开了，**重启后我实测仍然没有该特权**（`New-Item -ItemType SymbolicLink` 依旧报"需要管理员权限"）。
- 因此 ohpm 必须靠管理员令牌跑。`script\build-all.bat` 用 `Start-Process -Verb RunAs` 自提权解决了这个问题（用户只需要在 UAC 上点"是"，如果换 CLI agent，直接在管理员终端里跑 `build.ps1` 即可）。

---

## 7. 下一个该做的事（按性价比）

### 7.1 先复验白屏修复（10 分钟，必须先做）

```powershell
powershell -ExecutionPolicy Bypass -File .\script\build.ps1 -Platform ohos-arm64 -Clean
# 然后按 §4.3 签名、安装、启动、截图
```
**验收标准**：截图里能看到 App 的真实界面（引导页/首页/报错页都行），不是纯白。如果还是白屏，把 `main.dart` 临时指向 `lib/main_probe.dart` 再出一次诊断包，看 `_guard` 之后是哪一步在拖。

### 7.2 治本：给鸿蒙编 sqlite 原生库（这是阶段 3 的前置条件）

现状：`sqlite3` 和 `sqlite3_connection_pool` 的 native assets hook 不考虑 ohos 目标，直接产物是 **Linux/glibc** 的 .so（`libc.so.6` + `libgcc_s.so.1`）。按可行性排序：

1. **用 OHOS 的 clang 自己编这两个 .so**（最正）：OHOS SDK 里有 `...\sdk\default\openharmony\native\llvm\bin\clang.exe`，目标三元组 `aarch64-linux-ohos` / `x86_64-linux-ohos`，`--sysroot=...\native\sysroot`。sqlite3 是 amalgamation（源码在 pub-cache `sqlite3-3.5.2\src\`），`sqlite3_connection_pool` 的 C 源码也在它自己的 hook 里，改一下 hook 让它调 OHOS clang 即可。产物放到 hook 的 output 目录或 `ohos/entry/libs/<abi>/`。
2. **改 hook 判据**：看 `hook/build.dart` 里怎么选 target，把 `os == 'ohos'` 分支加进去，走本地 clang 而不是下载。
3. **绕开**：把 `sqlite3_connection_pool` 换成不依赖原生库的方案（`package:sqlite3` 的 FFI 直接调系统 sqlite？鸿蒙系统里没有 libsqlite3 给三方用，多半不行）。

另外 `.dart_tool/hooks_runner/shared/sqlite3/build/download-*/libsqlite3.so` 是从 GitHub 下的 **linux x64** 产物，本机 TLS 握手失败过，是走代理手工放的；换机器/清 `.dart_tool` 要重下。

### 7.3 然后才是阶段 3

`PORTING_NOTES.md` 有完整依赖表。已知要处理的：`volume_button_override`、`flutter_displaymode`、`dynamic_app_icon_flutter_plus`、`window_manager`、`local_auth`（鸿蒙版 `local_auth_ohos`），以及 Rust（`rust_lib_haka_comic` 没有 ohos 目标，导出 PDF/ZIP 目前不可用，只有这部分受影响）。

---

## 8. 本机工具链的坑（都踩过，解法可用）

| 坑 | 现象 | 解法 |
| :--- | :--- | :--- |
| 沙箱 PATH 重置 | dart 派生的子进程看不到 node/ohpm/npm | §6.3：构建必须在真实终端跑 |
| PowerShell 5.1 读 UTF-8 无 BOM | `ohos-env.ps1` 中文注释吞括号 → 解析失败 → `flutter` 不在 PATH | 脚本存成 **UTF-8 with BOM** |
| 沙箱/权限 | dart/pub 写 `%LOCALAPPDATA%\Pub`、`%TEMP%` 报 errno 5 | `ohos-env.ps1` 把这些目录指到 `.tooling/` |
| PowerShell 抓子进程输出 | `git.exe` 报 `\\.\pipe\LOCAL\dotnet_*` 拒绝 | 用 `cmd /c "... > log 2>&1"`；`.tooling/flutter/bin/internal/update_engine_version.ps1` 两处 `git ls-files` 已本地改成 `Test-Path` |
| 引擎下载 404 | `flutter-ohos.obs.../engine_stamp.json` 404 | `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn` |
| hvigor 写 `~/.hvigor` EPERM | mkdir 被拒 | `USERPROFILE`/`HOME` 指到 `.tooling/home` |
| ohpm 死循环 | 100% CPU 不退出，栈停在 `SymlinkDir.doSymlinkError` | 用管理员令牌跑（有符号链接特权）；`script\build-all.bat` 自提权 |
| `pub get` 要求软链接 | `Building with plugins requires symlink support` | `flutter config --no-enable-windows-desktop --no-enable-linux-desktop` |
| pub git clone 太长路径 | `Filename too long` | `GIT_CONFIG_COUNT/KEY_0/VALUE_0` 设 `core.longpaths=true` |
| git-lfs | smudge 失败导致 pub get 失败 | `GIT_LFS_SKIP_SMUDGE=1` |
| 网络 | github 直连 schannel 失败 | 代理 `127.0.0.1:7890`；git 用 `-c http.sslBackend=openssl` |
| 手机锁屏 | `aa start` 失败 10106102 | 需要用户解锁 |
| Dart 日志不可见 | 真机 hilog 里没有任何 Dart 输出 | 把信息渲染到屏幕上（`main_probe.dart`） |

---

## 9. 事故记录（**必须知道，红线**）

2026-12-02 早上，上一任 agent 为了清桌面重复图标，在用户手机上执行了：

```
bm uninstall -n com.example.comicflow
bm uninstall -n com.example.p1liplus
bm uninstall -n com.example.piliplus.sd
```

**这三个不是我们装的**，是用户自己从应用市场装的第三方应用（Pili Plus 等）。git 历史证明本项目只用过 `com.github.raoxwup.haka_comic` 和 `com.raoxwup.hakacomic` 两个包名。用户的安装包和数据已被删除且不可恢复，用户对此非常愤怒。

**由此确立的硬规则**：
- 这台设备上**只允许碰 `com.raoxwup.hakacomic`** 一个包。
- **永远不要卸载/清理/覆盖任何不是自己装的东西**，即使看起来像垃圾、像重复、像自己留下的。
- 要动设备上的东西之前先确认归属；归属不明就当它是用户的。

---

## 10. 文件与日志索引

| 路径 | 是什么 |
| :--- | :--- |
| `AGENTS.md` | 原始任务书（分阶段要求 + 规则） |
| `PORTING_NOTES.md` | 过程记录（阶段 0/1 的表、阶段 2 的坑） |
| `HANDOFF.md` | 本文件 |
| `script/ohos-env.ps1` | 会话级环境脚本，**所有命令前先 `.` 点它** |
| `script/build.ps1` | 构建入口（直连 dart 跑 flutter_tools 快照 + 产物校验） |
| `script/build-all.bat` | 双击自提权，arm64 + x64 一起编 |
| `lib/main_probe.dart` | 启动流程逐步诊断入口（`--target` 指定，不动 `main.dart`） |
| `lib/startup_prepare.dart` | 启动流程本体；已加 `_guard` 容错 |
| `ohos/` | 鸿蒙工程（已提交） |
| `.tooling/flutter/` | 鸿蒙版 Flutter SDK（gitignore，**含本地补丁**） |
| `.tooling/pub-cache/` | pub 缓存（gitignore） |
| `.tooling/sign/` | 签名产物和 `.p7b`（gitignore，**不要提交**） |
| `.tooling/shots/` | 所有截图（本地） |
| `.tooling/logs/` | 所有构建/调试日志 |

关键日志/截图：
- `.tooling\shots\probe1.jpeg`、`probe2.jpeg`：**白屏根因的现场证据**（屏幕上那几行 OK/ERR）
- `.tooling\logs\build_ohos-x64.log`：x64 构建成功（57s，无错误）
- `.tooling\sign\probe-arm64-signed.hap`：**当前唯一真实的 arm64 包**（但入口是探针，不是正式 App）
- `.tooling\out-x64-unsigned.hap`：x64 未签名包（13:46）
- `.tooling\logs\build_x64o.log`：历史上 59 条 ArkTS 报错的那次（16 万字符，别整读）
- `.tooling\logs\hilog2.txt`：早先真机白屏的 hilog
