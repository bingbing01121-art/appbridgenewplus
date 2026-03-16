/// 该文件定义了 AppBridge 的下载模块 [DownloadModule]。
/// 此模块提供了 H5 页面与原生应用交互的文件下载功能，
/// 包括普通文件下载、M3U8 视频下载及转换为 MP4、下载任务管理（暂停、恢复、取消、查询状态和列表），
/// 以及 APK 文件的下载、安装、打开和安装状态查询。
/// 此外，它还负责缓存大小的获取和清理。
library;
import 'package:appbridgenewplus/appbridgenew.dart';
import 'package:flutter/material.dart';

import 'dart:io' as io;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bridge_response.dart';
import 'base_module.dart';

import '../../appbridgenew_platform_interface.dart';

// Download模块实现
typedef EventEmitter = Future<void> Function(String event, dynamic payload);

/*
 * Download模块实现
 */
class DownloadModule extends BaseModule {
  // 方法通道
  final MethodChannel _methodChannel;
  // 事件发送器
  final EventEmitter eventEmitter;
  // 默认下载目录路径键
  static const String _defaultDownloadDirPathKey = 'defaultDownloadDirPath';

  /*
   * DownloadModule 构造函数
   */
  DownloadModule(this._methodChannel, this.eventEmitter);

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'start':
        return await _startDownload(params);
      case 'pause':
        return await _pauseDownload(params);
      case 'resume':
        return await _resumeDownload(params);
      case 'cancel':
        return await _cancelDownload(params);
      case 'status':
        return await _getDownloadStatus(params);
      case 'list':
        return await _getDownloadList();
      case 'm3u8':
        return await _downloadM3u8(params);
      case 'm3u8Pause':
        final id = params['id'] as String?;
        if (id == null) {
          return BridgeResponse.error(-1, 'm3u8Pause 需要 ID。');
        }
        return BridgeResponse.success(await AppbridgenewPlatform.instance.downloadM3u8Pause(id));
      case 'm3u8Resume':
        final id = params['id'] as String?;
        if (id == null) {
          return BridgeResponse.error(-1, 'm3u8Resume 需要 ID。');
        }
        return BridgeResponse.success(await AppbridgenewPlatform.instance.downloadM3u8Resume(id));
      case 'm3u8Cancel':
        final id = params['id'] as String?;
        if (id == null) {
          return BridgeResponse.error(-1, 'm3u8Cancel 需要 ID。');
        }
        return BridgeResponse.success(await AppbridgenewPlatform.instance.downloadM3u8Cancel(id));
      case 'm3u8Status':
        final id = params['id'] as String?;
        if (id == null) {
          return BridgeResponse.error(-1, 'm3u8Status 需要 ID。');
        }
        return BridgeResponse.success(await AppbridgenewPlatform.instance.downloadM3u8Status(id));
      case 'm3u8ToMp4':
        final url = params['url'] as String?;
        final id = params['id'] as String?;
        final saveToDir = params['saveToDir'] as String?;
        final headers = params['headers'] as Map<String, String>?;
        if (url == null) {
          return BridgeResponse.error(-1, 'm3u8ToMp4 需要 URL。');
        }
        return BridgeResponse.success(await AppbridgenewPlatform.instance.downloadM3u8ToMp4(url: url, id: id, saveToDir: saveToDir, headers: headers));
      case 'getDefaultDir':
        return await _getDefaultDir();
      case 'setDefaultDir':
        return await _setDefaultDir(params);
      case 'getFilePath':
        return await _getFilePath(params);
      case 'download':
        return await _downloadApk(params);
      case 'install':
        return await _installApk(params);
      case 'open':
        return await _openApk(params);
      case 'isInstalled':
        return await _isApkInstalled(params);
      case 'getSize':
        return await _getCacheSize();
      case 'clear':
        return await _clearCache(params);
      case 'getThumbnail':
        return _unsupportedResponse('download.getThumbnail');
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'download.start',
      'download.pause',
      'download.resume',
      'download.cancel',
      'download.status',
      'download.list',
      'download.m3u8',
      'download.m3u8ToMp4',
      'download.getDefaultDir',
      'download.setDefaultDir',
      'download.getFilePath',
      'apk.download',
      'apk.install',
      'apk.open',
      'apk.isInstalled',
      'cache.getSize',
      'cache.clear',
    ];
  }

  // 不支持的响应
  BridgeResponse _unsupportedResponse(String method) {
    return BridgeResponse.error(-1, '$method 在此版本中不受支持，因为它不包含 flutter_downloader。');
  }

  /*
   * 开始下载
   */
  Future<BridgeResponse> _startDownload(Map<String, dynamic> params) async {
    final url = params['url'] as String?;
    if (url == null) {
      return BridgeResponse.error(-1, '开始下载需要 URL。');
    }

    int totalBytes = 0;
    try {
      final response = await http.head(Uri.parse(url));
      if (response.statusCode == 200) {
        totalBytes = int.tryParse(response.headers['content-length'] ?? '0') ?? 0;
      }
    } catch (e) {
    }

    final fileName = params['fileName'] as String?;

    final directory = await getExternalStorageDirectory();
    if (directory == null) {
      return BridgeResponse.error(-1, '外部存储目录不可用。');
    }
    final savedDir = '${directory.path}/Download';

    await io.Directory(savedDir).create(recursive: true);

    final taskId = await FlutterDownloader.enqueue(
      url: url,
      headers: params['headers'] as Map<String, String>? ?? {},
      savedDir: savedDir,
      fileName: fileName,
      showNotification: true,
      openFileFromNotification: true,
      saveInPublicStorage: false,
    );

    if (taskId != null) {
      if (totalBytes > 0) {
        Appbridgenew().downloadTaskTotalBytes[taskId] = totalBytes;
      }
      final String? expectedFilePath = fileName != null ? '$savedDir/$fileName' : null;
      eventEmitter('download.started', {
        'id': taskId,
        'path': expectedFilePath,
        'url': url,
        'fileName': fileName,
        'savedDir': savedDir,
      });
    }

    return BridgeResponse.success({'id': taskId});
  }

  // 获取保存目录
  Future<String> _getSavedDir(String? saveTo) async {
    if (saveTo != null && saveTo.isNotEmpty) {
      return saveTo;
    }
    final prefs = await SharedPreferences.getInstance();
    final defaultDownloadDirPath = prefs.getString(_defaultDownloadDirPathKey);
    if (defaultDownloadDirPath != null && defaultDownloadDirPath.isNotEmpty) {
      return defaultDownloadDirPath;
    }
    return (await getApplicationDocumentsDirectory()).path;
  }

  /*
   * 暂停下载
   */
  Future<BridgeResponse> _pauseDownload(Map<String, dynamic> params) async {
    final taskId = params['id'] as String?;
    if (taskId == null) {
      return BridgeResponse.error(-1, '暂停下载需要任务 ID。');
    }
    await FlutterDownloader.pause(taskId: taskId);
    return BridgeResponse.success(null);
  }

  /*
   * 继续下载
   */
  Future<BridgeResponse> _resumeDownload(Map<String, dynamic> params) async {
    final taskId = params['id'] as String?;
    if (taskId == null) {
      return BridgeResponse.error(-1, '继续下载需要任务 ID。');
    }
    final newTaskId = await FlutterDownloader.resume(taskId: taskId);

    if (newTaskId != null && newTaskId != taskId) {
      final appBridge = Appbridgenew();
      final totalBytes = appBridge.downloadTaskTotalBytes.remove(taskId);
      if (totalBytes != null) {
        appBridge.downloadTaskTotalBytes[newTaskId] = totalBytes;
      }
      final lastTime = appBridge.lastProgressTime.remove(taskId);
      if (lastTime != null) {
        appBridge.lastProgressTime[newTaskId] = lastTime;
      }
      final lastBytes = appBridge.lastProgressBytes.remove(taskId);
      if (lastBytes != null) {
        appBridge.lastProgressBytes[newTaskId] = lastBytes;
      }
    }

    return BridgeResponse.success({'id': newTaskId});
  }

  /*
   * 取消下载
   */
  Future<BridgeResponse> _cancelDownload(Map<String, dynamic> params) async {
    final taskId = params['id'] as String?;
    if (taskId == null) {
      return BridgeResponse.error(
          -1, '取消下载需要任务 ID。');
    }
    await FlutterDownloader.cancel(taskId: taskId);
    return BridgeResponse.success(null);
  }

  /*
   * 获取下载状态
   */
  Future<BridgeResponse> _getDownloadStatus(Map<String, dynamic> params) async {
    final taskId = params['id'] as String?;
    if (taskId == null) {
      return BridgeResponse.error(
          -1, '获取下载状态需要任务 ID。');
    }
    final tasks = await FlutterDownloader.loadTasksWithRawQuery(
        query: 'SELECT * FROM task WHERE task_id = \'$taskId\'');
    if (tasks == null || tasks.isEmpty) {
      return BridgeResponse.error(-1, '未找到任务。');
    }
    final task = tasks.first;
    return BridgeResponse.success({
      'id': task.taskId,
      'status': task.status.toString(),
      'progress': task.progress,
      'url': task.url,
      'fileName': task.filename,
      'savedDir': task.savedDir,
    });
  }

  /*
   * 获取下载列表
   */
  Future<BridgeResponse> _getDownloadList() async {
    final tasks = await FlutterDownloader.loadTasks();
    if (tasks == null) {
      return BridgeResponse.success([]);
    }
    final taskMap = tasks
        .map((task) => {
      'id': task.taskId,
      'status': task.status.toString(),
      'progress': task.progress,
      'url': task.url,
      'fileName': task.filename,
      'savedDir': task.savedDir,
    })
        .toList();
    return BridgeResponse.success(taskMap);
  }

  /*
   * 下载 m3u8
   */
  Future<BridgeResponse> _downloadM3u8(Map<String, dynamic> params) async {
    try {
      final Map<String, dynamic> result =
      await AppbridgenewPlatform.instance.downloadM3u8(
        url: params['url'] as String? ?? '',
        id: params['id'] as String?,
        saveToDir: params['saveToDir'] as String?,
        tsConcurrency: params['tsConcurrency'] as int?,
        headers: params['headers'] as Map<String, String>?,
        duration: params['duration'] as int?,
        checkThumbnailCache: params['checkThumbnailCache'] as bool?,
      );
      return BridgeResponse.success(result);
    } catch (e) {
      return BridgeResponse.error(-1, 'M3U8 下载失败: $e');
    }
  }

  /*
   * 获取默认下载目录
   */
  Future<BridgeResponse> _getDefaultDir() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final defaultDownloadDirPath =
      prefs.getString(_defaultDownloadDirPathKey);
      if (defaultDownloadDirPath != null && defaultDownloadDirPath.isNotEmpty) {
        return BridgeResponse.success(defaultDownloadDirPath);
      } else {
        final downloadDir = await getApplicationDocumentsDirectory();
        return BridgeResponse.success(downloadDir.path);
      }
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 设置默认下载目录
   */
  Future<BridgeResponse> _setDefaultDir(Map<String, dynamic> params) async {

    try {
      final path = params['path'] as String?;
      if (path == null) {
        return BridgeResponse.error(-1, '路径是必需的');
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_defaultDownloadDirPathKey, path);
      return BridgeResponse.success(true);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取文件路径
   */
  Future<BridgeResponse> _getFilePath(Map<String, dynamic> params) async {
    final taskId = params['id'] as String?;
    if (taskId == null) {
      return BridgeResponse.error(-1, '获取文件路径需要任务 ID。');
    }
    final tasks = await FlutterDownloader.loadTasksWithRawQuery(
        query: 'SELECT * FROM task WHERE task_id = \'$taskId\'');
    if (tasks == null || tasks.isEmpty) {
      return BridgeResponse.error(-1, '未找到任务。');
    }
    final task = tasks.first;
    return BridgeResponse.success('${task.savedDir}/${task.filename}');
  }

  /*
   * 下载 APK
   */
  Future<BridgeResponse> _downloadApk(Map<String, dynamic> params) async {
    final url = params['url'] as String?;
    if (url == null) {
      return BridgeResponse.error(-1, '下载 APK 需要 URL。');
    }

    try {
      final Map<String, dynamic> result =
      await AppbridgenewPlatform.instance.apkDownload(
        url: url,
        id: params['id'] as String?,
        saveToDir: params['saveTo'] as String?,
        headers: params['headers'] as Map<String, String>?,
      );
      return BridgeResponse.success(result);
    } catch (e) {
      return BridgeResponse.error(-1, 'APK 下载失败: $e');
    }
  }

  /*
   * 安装 APK
   */
  Future<BridgeResponse> _installApk(Map<String, dynamic> params) async {
    if (!io.Platform.isAndroid) {
      return BridgeResponse.error(-1, '仅支持安卓平台');
    }
    try {
      final path = params['path'] as String?;
      if (path == null) {
        return BridgeResponse.error(-1, '路径是必需的');
      }
      final bool? success =
      await AppbridgenewPlatform.instance.apkInstall(path);
      return BridgeResponse.success(success ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 打开 APK
   */
  Future<BridgeResponse> _openApk(Map<String, dynamic> params) async {

    try {
      final packageName = params['packageName'] as String?;
      final scheme = params['scheme'] as String?;
      final appParams = params['params'] as Map<String, dynamic>?;

      if (packageName == null) {
        return BridgeResponse.error(-1, '包名是必需的');
      }
      final bool? success = await AppbridgenewPlatform.instance.apkOpen(packageName, scheme: scheme, params: appParams);
      return BridgeResponse.success(success ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * APK 是否已安装
   */
  Future<BridgeResponse> _isApkInstalled(Map<String, dynamic> params) async {

    try {
      final packageName = params['packageName'] as String?;
      if (packageName == null) {
        return BridgeResponse.error(-1, '包名是必需的');
      }
      final bool? isInstalled =
      await AppbridgenewPlatform.instance.apkIsInstalled(packageName);
      return BridgeResponse.success(isInstalled ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取缓存大小
   */
  Future<BridgeResponse> _getCacheSize() async {
    try {
      int totalSize = 0;

      final tasks = await FlutterDownloader.loadTasks();
      if (tasks != null) {
        for (var task in tasks) {
          if (task.status == DownloadTaskStatus.complete) {
            final file = io.File('${task.savedDir}/${task.filename}');
            if (await file.exists()) {
              totalSize += await file.length();
            }
          }
        }
      }

      try {
        final tempDir = await getTemporaryDirectory();
        if (await tempDir.exists()) {
          totalSize += await _getDirectorySize(tempDir);
        }
      } catch (e) {
      }

      try {
        final appSupportDir = await getApplicationDocumentsDirectory();
        if (await appSupportDir.exists()) {
          totalSize += await _getDirectorySize(appSupportDir);
        }
      } catch (e) {
      }

      final webViewCacheSize =
          await AppbridgenewPlatform.instance.getWebViewCacheSize() ?? 0;
      totalSize += webViewCacheSize;

      return BridgeResponse.success({
        'size': totalSize,
        'unit': 'bytes',
      });
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  // 辅助函数：递归计算目录大小
  Future<int> _getDirectorySize(io.Directory dir) async {
    int size = 0;
    try {
      if (dir.existsSync()) {
        final List<io.FileSystemEntity> files = dir.listSync(
            recursive: true,
            followLinks: false);
        for (final io.FileSystemEntity file in files) {
          if (file is io.File) {
            size += await file.length();
          }
        }
      }
    } catch (e) {
    }
    return size;
  }

  /*
   * 清除缓存
   */
  Future<BridgeResponse> _clearCache(Map<String, dynamic> params) async {
    final type = params['type'] as String?;

    try {
      if (type == 'all' || type == null) {
        final tasks = await FlutterDownloader.loadTasks();
        if (tasks != null) {
          for (var task in tasks) {
            await FlutterDownloader.remove(
                taskId: task.taskId, shouldDeleteContent: true);
          }
        }
        
        try {
          final tempDir = await getTemporaryDirectory();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
            await tempDir.create();
          }
        } catch (e) {
        }

        try {
          final appSupportDir = await getApplicationDocumentsDirectory();
          if (await appSupportDir.exists()) {
            await appSupportDir.delete(recursive: true);
            await appSupportDir.create();
          }
        } catch (e) {
        }

        await AppbridgenewPlatform.instance.clearWebViewData();
        await AppbridgenewPlatform.instance.clearImageCache();
        eventEmitter('cache.cleared', {});
        return BridgeResponse.success(true);
      } else if (type == 'images') {
        final bool? success =
        await AppbridgenewPlatform.instance.clearImageCache();
        return BridgeResponse.success(success ?? false);
      } else if (type == 'webview') {
        final bool? success =
        await AppbridgenewPlatform.instance.clearWebViewData();
        return BridgeResponse.success(success ?? false);
      } else if (type == 'storage') {
        return BridgeResponse.error(
            -1, '缓存类型“storage”由存储模块处理，而不是此处。');
      } else {
        return BridgeResponse.error(-1, '未知缓存类型: $type');
      }
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取 M3U8 缩略图
   */
  Future<BridgeResponse> _getThumbnailForM3u8(
      Map<String, dynamic> params) async {
    return BridgeResponse.error(-1,
        'M3U8 缩略图生成不受支持，因为 ffmpeg_kit_flutter_new 不可用。');
  }
}