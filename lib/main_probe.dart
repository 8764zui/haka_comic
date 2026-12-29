// 诊断用入口：把 StartupPrepare 里的每一步拆开单独跑，并把结果直接画到屏幕上。
// 这样即使 hilog 看不到 Dart 输出，一张截图也能看出卡在哪一步。
//
// 构建：flutter build hap --debug --target-platform ohos-arm64 --target lib/main_probe.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:haka_comic/config/app_config.dart';
import 'package:haka_comic/config/setup_config.dart';
import 'package:haka_comic/database/download_task_helper.dart';
import 'package:haka_comic/database/history_helper.dart';
import 'package:haka_comic/database/images_helper.dart';
import 'package:haka_comic/database/local_favorites_helper.dart';
import 'package:haka_comic/database/read_record_helper.dart';
import 'package:haka_comic/database/tag_block_helper.dart';
import 'package:haka_comic/database/word_block_helper.dart';
import 'package:haka_comic/rust/frb_generated.dart';
import 'package:haka_comic/utils/log.dart';
import 'package:haka_comic/utils/common.dart';

final _lines = ValueNotifier<List<String>>(<String>['PROBE START']);

void _add(String s) {
  _lines.value = [..._lines.value, s];
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _ProbeApp());
  unawaited(_runSteps());
}

Future<void> _step(String name, Future<void> Function() body) async {
  final sw = Stopwatch()..start();
  try {
    await body().timeout(const Duration(seconds: 8));
    _add('OK   $name (${sw.elapsedMilliseconds}ms)');
  } on TimeoutException {
    _add('HANG $name (>8000ms)  <-- 卡住');
  } catch (e) {
    _add('ERR  $name: $e');
  }
}

Future<void> _runSteps() async {
  _add('platform ohos=$isOhos android=$isAndroid desktop=$isDesktop');
  await _step('AppConf.initialize', AppConf.initialize);
  await _step('SetupConf.initialize', SetupConf.initialize);
  await _step('RustLib.init', () async {
    try {
      await RustLib.init();
    } catch (_) {
      // 鸿蒙上没有 rust 原生库，忽略
    }
  });
  await _step('HistoryHelper', () => HistoryHelper().initialize());
  await _step('ImagesHelper', () => ImagesHelper().initialize());
  await _step('ReadRecordHelper', () => ReadRecordHelper().initialize());
  await _step('TagBlockHelper', () => TagBlockHelper().initialize());
  await _step('WordBlockHelper', () => WordBlockHelper().initialize());
  await _step('DownloadTaskHelper', () => DownloadTaskHelper().initialize());
  await _step('LocalFavoritesHelper', () => LocalFavoritesHelper().initialize());
  await _step('Log.initialize', Log.initialize);
  _add('PROBE DONE');
}

class _ProbeApp extends StatelessWidget {
  const _ProbeApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF1B5E20),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ValueListenableBuilder<List<String>>(
              valueListenable: _lines,
              builder: (context, lines, _) {
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'PROBE',
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final line in lines)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            line,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.35,
                              color: line.startsWith('OK')
                                  ? Colors.white
                                  : line.startsWith('HANG')
                                      ? Colors.amberAccent
                                      : line.startsWith('ERR')
                                          ? Colors.redAccent
                                          : Colors.white70,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
