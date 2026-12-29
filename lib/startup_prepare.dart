import 'package:material_ui/material_ui.dart';
import 'package:haka_comic/config/app_config.dart';
import 'package:haka_comic/config/setup_config.dart';
import 'package:haka_comic/database/download_task_helper.dart';
import 'package:haka_comic/database/history_helper.dart';
import 'package:haka_comic/database/images_helper.dart';
import 'package:haka_comic/database/local_favorites_helper.dart';
import 'package:haka_comic/database/read_record_helper.dart';
import 'package:haka_comic/database/tag_block_helper.dart';
import 'package:haka_comic/database/word_block_helper.dart';
import 'package:haka_comic/network/proxy_controller.dart';
import 'package:haka_comic/rust/frb_generated.dart';
import 'package:haka_comic/network/proxy_overrides.dart';
import 'package:haka_comic/utils/common.dart';
import 'package:haka_comic/views/download/background_downloader.dart';
import 'package:haka_comic/views/download/download_storage_migration.dart';
import 'package:haka_comic/views/download/local_comic_importer.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:haka_comic/utils/log.dart';

class StartupPrepare {
  /// 初始化
  static Future<List<void>> prepare() async {
    await Future.wait([
      _guard('AppConf', AppConf.initialize),
      _guard('SetupConf', SetupConf.initialize),
      _initializeRustLib(),
    ]);

    await _recoverPendingDownloadStorageOperations();

    // 在主 Isolate 安装全局代理覆盖层，所有 HttpClient 创建时都将经过此覆盖层。
    ProxyHttpOverrides.install();
    appProxyController.start();

    return Future.wait([
      _guard('HistoryHelper', () => HistoryHelper().initialize()),
      _guard('ImagesHelper', () => ImagesHelper().initialize()),
      _guard('ReadRecordHelper', () => ReadRecordHelper().initialize()),
      _initializeBackgroundDownloader(),
      _guard('TagBlockHelper', () => TagBlockHelper().initialize()),
      _guard('WordBlockHelper', () => WordBlockHelper().initialize()),
      _guard('DownloadTaskHelper', () => DownloadTaskHelper().initialize()),
      _guard('LocalFavoritesHelper', () => LocalFavoritesHelper().initialize()),
      if (isAndroid) FlutterDisplayMode.setHighRefreshRate(),
      _guard('Log', Log.initialize),
    ]);
  }
}

/// 单个初始化步骤失败（比如鸿蒙上 sqlite3 原生库暂时加载不了）不应该阻断启动：
/// 之前的写法是整个 Future.wait 一起失败，导致 runApp 永远不执行 —— 也就是纯白屏。
Future<void> _guard(String name, Future<void> Function() body) async {
  try {
    await body();
  } catch (error, stackTrace) {
    Log.e(
      'Startup step failed: $name (应用继续启动)',
      error: error,
      stackTrace: stackTrace,
    );
  }
}


/// 鸿蒙（ohos）上暂时没有 rust_lib_haka_comic 的原生库（cargokit 不支持 ohos 目标），
/// 加载失败不应阻断启动：只有「导出 PDF/ZIP」会受影响，调用处已有 try/catch。
/// 等阶段 4 补上 aarch64-unknown-linux-ohos 交叉编译后再打开。
Future<void> _initializeRustLib() async {
  try {
    await RustLib.init();
  } catch (error, stackTrace) {
    Log.e(
      'RustLib initialization failed, export features disabled',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

Future<void> _recoverPendingDownloadStorageOperations() async {
  try {
    await DownloadStorageMigrator.recoverPendingMigration();
  } catch (error, stackTrace) {
    Log.e(
      'Recover pending download storage migration failed',
      error: error,
      stackTrace: stackTrace,
    );
  }
  try {
    await LocalComicImporter.recoverPendingImport();
  } catch (error, stackTrace) {
    Log.e(
      'Recover pending local comic import failed',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

Future<void> _initializeBackgroundDownloader() async {
  try {
    await BackgroundDownloader.initialize();
  } catch (error, stackTrace) {
    Log.e(
      'BackgroundDownloader initialization failed',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// 在显示桌面窗口之前恢复上次保存的窗口状态。
Window? prepareDesktopWindow() {
  if (!isDesktop) return null;

  final window = WindowManager.instance.getCurrent();
  if (window == null) {
    Log.w('Could not resolve the desktop window during startup');
    return null;
  }

  final conf = AppConf();
  final x = conf.windowX;
  final y = conf.windowY;
  final width = conf.windowWidth;
  final height = conf.windowHeight;
  final size = width != null && height != null
      ? Size(width, height)
      : const Size(900, 620);

  window.titleBarStyle = TitleBarStyle.normal;
  window.backgroundColor = Colors.transparent.toNative();
  window.isVisibleInTaskbar = true;
  window.isResizable = true;
  window.minimumSize = const Size(780, 550).toNative();

  if (x != null && y != null) {
    window.bounds = (Offset(x, y) & size).toNative();
  } else {
    window.setSize(size.toNative(), false);
    window.center();
  }

  if (conf.windowFullscreen == true) {
    window.isFullScreen = true;
  }
  return window;
}
