/// AppBridgeNew 插件的核心实现。
/// 该文件定义了 AppBridge 类的单例模式，负责管理所有模块（如核心、事件、应用、导航、UI、存储等），
/// 并处理 Flutter 侧与 H5 页面以及原生功能之间的通信、事件分发和方法路由。
/// 它是整个 AppBridge 体系的入口点和调度中心。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'appbridgenewplus_platform_interface.dart';
import 'src/models/bridge_response.dart';
import 'src/modules/core_module.dart';
import 'src/modules/events_module.dart';
import 'src/modules/app_module.dart';
import 'src/modules/nav_module.dart';
import 'src/modules/ui_module.dart';
import 'src/modules/storage_module.dart';
import 'src/modules/permission_module.dart';
import 'src/modules/device_module.dart';
import 'src/modules/auth_module.dart';
import 'src/modules/payment_module.dart';
import 'src/modules/download_module.dart';
import 'src/modules/deeplink_module.dart';
import 'src/modules/liveactivity_module.dart';
import 'src/modules/video_module.dart';
import 'src/modules/novel_module.dart';
import 'src/modules/comics_module.dart';
import 'src/modules/live_module.dart';
import 'src/modules/post_module.dart';
import 'src/modules/base_module.dart';

// 导出公共 UI 页面和模型，供插件用户直接使用
export 'src/models/bridge_response.dart';
export 'src/models/version_info.dart';
export 'src/models/device_info.dart';
export 'src/models/environment_info.dart';
export 'src/ui/video_player_page.dart';
export 'src/ui/novel_reader_page.dart';
export 'src/ui/comics_reader_page.dart';
export 'src/ui/post_reader_page.dart';
export 'app_bridge_webview.dart';
export 'event_service.dart';

// 类型定义
// 设置导航栏标题的回调
typedef NavSetTitleCallback = void Function(String title, String? subtitle);
// 设置导航栏显隐、颜色和样式的回调
typedef NavSetBarsCallback = void Function(
    bool? hidden, String? color, String? style);
// 替换当前页面的回调
typedef NavReplaceCallback = void Function(String url, String? title);
// 打开新页面的回调
typedef NavOpenCallback = void Function(String url);
// 关闭当前页面的回调
typedef NavCloseCallback = void Function();
// 添加桌面快捷方式的回调
typedef OnAddShortcutCallback = Future<BridgeResponse> Function(
    String title, String url);
// 更换应用图标的回调
typedef OnAppIconCallback = Future<BridgeResponse> Function(String styleId);
// 检查应用更新的回调
typedef OnAppUpdateCheckCallback = Future<BridgeResponse> Function();
// 应用更新的回调
typedef OnAppUpdateApplyCallback = Future<BridgeResponse> Function(String? url);
// 应用生命周期变化的回调
typedef OnAppLifecycleChangeCallback = void Function(String status);
// 网络状态变化的回调
typedef OnNetworkChangeCallback = void Function(String networkType);
// 主题变化的回调
typedef OnThemeChangeCallback = void Function(String theme);
// 屏幕方向变化的回调
typedef OnScreenOrientationChangeCallback = void Function(String orientation);
// 区域设置变化的回调
typedef OnLocaleChangeCallback = void Function(String locale);

/*
 * AppBridge 核心类，单例模式
 */
class Appbridgenew {
  // Appbridgenew 的单例实例
  static final Appbridgenew _instance = Appbridgenew._internal();

  /*
   * Appbridgenew 的工厂构造函数
   */
  factory Appbridgenew() {
    return _instance;
  }

  // 存储每个下载任务的总字节数
  final Map<String, int> downloadTaskTotalBytes = {};

  // 用于计算下载速度的状态
  final Map<String, int> lastProgressTime = {};
  // 用于计算下载速度的状态
  final Map<String, int> lastProgressBytes = {};

  // m3u8 下载进度流控制器
  final StreamController<Map<String, dynamic>>
      _onM3u8DownloadProgressController = StreamController.broadcast();

  // m3u8 下载进度流
  Stream<Map<String, dynamic>> get onM3u8DownloadProgressStream =>
      _onM3u8DownloadProgressController.stream;

  // 画中画模式变化流控制器
  final StreamController<Map<String, dynamic>> _onPiPModeChangedController =
      StreamController.broadcast();

  // 画中画模式变化流
  Stream<Map<String, dynamic>> get onPiPModeChangedStream =>
      _onPiPModeChangedController.stream;

  // 视频状态变化流控制器
  final StreamController<Map<String, dynamic>> _onVideoStateChangedController =
      StreamController.broadcast();

  // 视频状态变化流
  Stream<Map<String, dynamic>> get onVideoStateChangedStream =>
      _onVideoStateChangedController.stream;

  // m3u8 缩略图生成流控制器
  final StreamController<Map<String, dynamic>>
      _onM3u8ThumbnailsGeneratedController = StreamController.broadcast();

  // m3u8 缩略图生成流
  Stream<Map<String, dynamic>> get onM3u8ThumbnailsGeneratedStream =>
      _onM3u8ThumbnailsGeneratedController.stream;

  // 内部 Dart 事件处理的流控制器
  final StreamController<Map<String, dynamic>> _internalEventController =
      StreamController.broadcast();

  /*
   * 监听内部 Dart 事件
   */
  StreamSubscription<Map<String, dynamic>> on(
      String eventName, Function(Map<String, dynamic>) handler) {
    return _internalEventController.stream
        .where((eventMap) => eventMap['event'] == eventName)
        .listen(handler);
  }

  /*
   * Appbridgenew 类的内部构造函数
   */
  Appbridgenew._internal() {
    _appMethodChannel = const MethodChannel('com.example.appbridgenewplus/app');
    AppbridgenewPlatform.instance.navigatorKey = GlobalKey<NavigatorState>();

    _appMethodChannel?.setMethodCallHandler((MethodCall call) async {
      final Map<String, dynamic> args = call.arguments is Map
          ? Map<String, dynamic>.from(call.arguments)
          : {};

      switch (call.method) {
        case 'emitEvent':
          final String eventName = args['eventName'] as String;
          final Map<String, dynamic> payload = args['payload'] is Map
              ? Map<String, dynamic>.from(args['payload'])
              : {};

          _internalEventController
              .add({'event': eventName, 'payload': payload});

          break;

        case 'onDownloadUpdate':
          var id = args['id'] as String;
          var status = args['status'] as String;
          var progress = args['progress'] as int;
          var path = args['path'] as String?;
          var error = args['error'] as String?;
          var speed = (args['speed'] as num?)?.toDouble();

          String formattedSpeed = "0.00KB/s";
          if (speed != null && speed > 0) {
            if (speed >= 1024 * 1024) {
              formattedSpeed =
                  '${(speed / (1024 * 1024)).toStringAsFixed(2)} MB/s';
            } else if (speed >= 1024) {
              formattedSpeed = '${(speed / 1024).toStringAsFixed(2)} KB/s';
            } else {
              formattedSpeed = '${speed.toStringAsFixed(2)} B/s';
            }
          }

          Map<String, dynamic> eventPayload = {
            'id': id,
            'status': status,
            'progress': progress,
            'path': path,
            'error': error,
            'speed': formattedSpeed,
          };

          if (status == 'completed') {
            int? expectedTotalBytes = downloadTaskTotalBytes[id];
            if (path != null &&
                expectedTotalBytes != null &&
                expectedTotalBytes > 0) {
              final file = io.File(path);
              if (await file.exists()) {
                final int actualFileSize = await file.length();
                if (actualFileSize != expectedTotalBytes) {
                  status = 'failed';
                  error =
                      'File size mismatch. Expected: $expectedTotalBytes, Actual: $actualFileSize';
                  eventPayload['status'] = status;
                  eventPayload['error'] = error;
                  emitEvent('download.failed', eventPayload);
                } else {
                  emitEvent('download.completed', eventPayload);
                }
              } else {
                status = 'failed';
                error = 'Downloaded file not found at path: $path';
                eventPayload['status'] = status;
                eventPayload['error'] = error;
                emitEvent('download.failed', eventPayload);
              }
            } else {
              emitEvent('download.completed', eventPayload);
            }
          } else if (status == 'failed') {
            emitEvent('download.failed', eventPayload);
          } else if (status == 'canceled') {
            emitEvent('download.canceled', eventPayload);
          } else {
            emitEvent('download.progress', eventPayload);
          }
          break;

        case 'onM3u8DownloadProgress':
          final String id = args['id'] as String;
          final String status = args['status'] as String;
          final int progress = args['progress'] as int? ?? 0;
          final String? path = args['path'] as String?;
          final String? error = args['error'] as String?;
          final int? bytesDownloaded = args['bytesDownloaded'] as int?;
          final int? bytesTotal = args['bytesTotal'] as int?;

          Map<String, dynamic> payload = {
            'id': id,
            'status': status,
            'progress': progress,
            'path': path,
            'error': error,
            'bytesDownloaded': bytesDownloaded,
            'bytesTotal': bytesTotal,
          };

          if (status == 'downloading') {
            final String? speed = args['speed'] as String?;
            payload['speed'] = speed;
          }

          _onM3u8DownloadProgressController.add(payload);
          emitEvent('m3u8_download_progress', payload);

          if (status == 'completed') {
            emitEvent('download.completed', payload);
          } else if (status == 'failed') {
            emitEvent('download.failed', payload);
          }
          break;

        case 'onVideoStateChanged':
          _onVideoStateChangedController.add(args);
          final String id = args['id'] as String;
          final String state = args['state'] as String;
          emitEvent(state, {'id': id});
          break;

        case 'onBookReady':
          emitEvent('book.ready', args);
          break;
        case 'onBookFavAdd':
          emitEvent('book.fav.add', args);
          break;
        case 'onBookFavRemove':
          emitEvent('book.fav.remove', args);
          break;
        case 'onBookPageChange':
          emitEvent('book.page.change', args);
          break;
        case 'onBookProgressUpdate':
          emitEvent('book.progress.update', args);
          break;
        case 'onBookFontChange':
          emitEvent('book.font.change', args);
          break;
        case 'onBookThemeChange':
          emitEvent('book.theme.change', args);
          break;
        case 'onBookBookmarkAdd':
          emitEvent('book.bookmark.add', args);
          break;
        case 'onBookBookmarkRemove':
          emitEvent('book.bookmark.remove', args);
          break;
        case 'onBookTtsStart':
          emitEvent('book.tts.start', args);
          break;
        case 'onBookTtsStop':
          emitEvent('book.tts.stop', args);
          break;
        case 'onBookError':
          emitEvent('book.error', args);
          break;
        case 'novelReaderDismissed':
          Appbridgenew().notifyNovelReaderDismissed();
          break;
        case 'onVideoFullscreenChanged':
          final bool isFullscreen = args['isFullscreen'] as bool? ?? false;
          emitEvent(
              isFullscreen
                  ? 'player.fullscreen.enter'
                  : 'player.fullscreen.exit',
              {'isFullscreen': isFullscreen});
          break;
        case 'onVideoCommentNew':
          emitEvent('player.comment.new', args);
          break;
        case 'onVideoPiPChanged':
          final String id = args['id'] as String;
          final String state = args['state'] as String;
          final bool isInPiPMode = (state == 'player.pip.enter');
          final Map<String, dynamic> streamPayload = {
            'id': id,
            'isInPictureInPictureMode': isInPiPMode
          };
          _onPiPModeChangedController.add(streamPayload);
          emitEvent(state, {'id': id});
          break;

        case 'onComicsReady':
          emitEvent('comics.ready', args);
          break;
        case 'onComicsFavAdd':
          emitEvent('comics.fav.add', args);
          break;
        case 'onComicsFavRemove':
          emitEvent('comics.fav.remove', args);
          break;
        case 'onComicsPageChange':
          emitEvent('comics.page.change', args);
          break;
        case 'onComicsThemeChange':
          emitEvent('comics.theme.change', args);
          break;
        case 'onComicsBookmarkAdd':
          emitEvent('comics.bookmark.add', args);
          break;
        case 'onComicsBookmarkRemove':
          emitEvent('comics.bookmark.remove', args);
          break;
        case 'onComicsError':
          emitEvent('comics.error', args);
          break;

        case 'onAppResume':
          _onAppResumeCallback?.call(args['status'] as String);
          emitEvent('app.resume', args);
          break;
        case 'onAppPause':
          _onAppPauseCallback?.call(args['status'] as String);
          emitEvent('app.pause', args);
          break;
        case 'onNetworkChange':
          _onNetworkChangeCallback?.call(args['networkType'] as String);
          emitEvent('network.change', args);
          break;
        case 'onThemeChange':
          _onThemeChangeCallback?.call(args['theme'] as String);
          emitEvent('theme.change', args);
          break;
        case 'onScreenOrientationChange':
          _onScreenOrientationChangeCallback
              ?.call(args['orientation'] as String);
          emitEvent('screen.orientation.change', args);
          break;
        case 'onLocaleChange':
          _onLocaleChangeCallback?.call(args['locale'] as String);
          emitEvent('locale.change', args);
          break;
        case 'onM3u8ThumbnailsGenerated':
          emitEvent('m3u8_thumbnails_generated', args);
          break;
        case 'onLiveActivityAction':
          final String id = args['id'] as String;
          final String action = args['action'] as String;
          switch (action) {
            case 'pause':
              await download?.handleMethod('pause', {'id': id});
              break;
            case 'resume':
              await download?.handleMethod('resume', {'id': id});
              break;
            case 'cancel':
              await download?.handleMethod('cancel', {'id': id});
              break;
            default:
          }
          break;
        default:
          break;
      }
    });

    _uiModule = UIModule();
    _eventsModule = EventsModule(null);
    _appModule = AppModule();
    _navModule = NavModule();
    _storageModule = StorageModule();
    _permissionModule = PermissionModule(emitEvent);
    _deviceModule = DeviceModule(_appMethodChannel!);
    _authModule = AuthModule();
    _paymentModule = PaymentModule();
    _downloadModule = DownloadModule(emitEvent);
    _deepLinkModule = DeepLinkModule(_uiModule);
    _videoModule = VideoModule();
    _videoModule?.setEmitEvent(emitEvent);
    _novelModule = NovelModule();
    _comicsModule = ComicsModule();
    _liveModule = LiveModule(emitEvent);
    _postModule = PostModule();
    _liveActivityModule = LiveActivityModule(_uiModule);

    final List<BaseModule> allModules = [
      _eventsModule!,
      _appModule!,
      _navModule!,
      _uiModule!,
      _storageModule!,
      _permissionModule!,
      _deviceModule!,
      _authModule!,
      _paymentModule!,
      _downloadModule!,
      _deepLinkModule!,
      _liveActivityModule!,
      _videoModule!,
      _novelModule!,
      _comicsModule!,
      _liveModule!,
      _postModule!
    ];

    _coreModule = CoreModule(_appMethodChannel!, allModules);
  }

  // WebView 控制器
  WebViewController? _webViewController;
  // 主 BuildContext
  BuildContext? _mainContext;
  // AppBridge 是否准备就绪
  bool _isReady = false;

  // 小说事件缓冲区
  final List<Map<String, dynamic>> _novelEventBuffer = [];
  // 原生小说阅读器是否处于活动状态
  bool _isNovelReaderActive = false;

  // WebView 控制器和 BuildContext 的映射
  final Map<WebViewController, BuildContext> _controllerContexts = {};

  // 活动的 WebView 控制器列表
  final List<WebViewController> _activeWebViewControllers = [];

  // 获取当前的 WebView 控制器
  WebViewController? get currentWebViewController {
    final controller = _activeWebViewControllers.isNotEmpty
        ? _activeWebViewControllers.last
        : null;
    return controller;
  }

  // 设置导航栏标题的回调
  NavSetTitleCallback? _onNavSetTitle;
  // 设置导航栏显隐、颜色和样式的回调
  NavSetBarsCallback? _onNavSetBars;
  // 替换当前页面的回调
  NavReplaceCallback? _onNavReplace;
  // 打开新页面的回调
  NavOpenCallback? _onNavOpen;
  // 关闭当前页面的回调
  NavCloseCallback? _onNavClose;
  // 添加桌面快捷方式的回调
  OnAddShortcutCallback? _onAddShortcut;
  // 更换应用图标的回调
  OnAppIconCallback? _onAppIcon;
  // 检查应用更新的回调
  OnAppUpdateCheckCallback? _onAppUpdateCheck;
  // 应用更新的回调
  OnAppUpdateApplyCallback? _onAppUpdateApply;
  // 应用恢复的回调
  OnAppLifecycleChangeCallback? _onAppResumeCallback;
  // 应用暂停的回调
  OnAppLifecycleChangeCallback? _onAppPauseCallback;
  // 网络状态变化的回调
  OnNetworkChangeCallback? _onNetworkChangeCallback;
  // 主题变化的回调
  OnThemeChangeCallback? _onThemeChangeCallback;
  // 屏幕方向变化的回调
  OnScreenOrientationChangeCallback? _onScreenOrientationChangeCallback;
  // 区域设置变化的回调
  OnLocaleChangeCallback? _onLocaleChangeCallback;

  // 获取设置导航栏标题的回调
  NavSetTitleCallback? get onNavSetTitle => _onNavSetTitle;

  // 获取设置导航栏显隐、颜色和样式的回调
  NavSetBarsCallback? get onNavSetBars => _onNavSetBars;

  // 获取替换当前页面的回调
  NavReplaceCallback? get onNavReplace => _onNavReplace;

  // 获取打开新页面的回调
  NavOpenCallback? get onNavOpen => _onNavOpen;

  // 获取关闭当前页面的回调
  NavCloseCallback? get onNavClose => _onNavClose;

  // 获取添加桌面快捷方式的回调
  OnAddShortcutCallback? get onAddShortcut => _onAddShortcut;

  // 获取更换应用图标的回调
  OnAppIconCallback? get onAppIcon => _onAppIcon;

  // 获取检查应用更新的回调
  OnAppUpdateCheckCallback? get onAppUpdateCheck => _onAppUpdateCheck;

  // 获取应用更新的回调
  OnAppUpdateApplyCallback? get onAppUpdateApply => _onAppUpdateApply;

  // 获取主题变化的回调
  OnThemeChangeCallback? get onThemeChange => _onThemeChangeCallback;

  /// 注册 WebView 控制器
  void registerWebViewController(
      WebViewController controller, BuildContext context) {
    if (!_activeWebViewControllers.contains(controller)) {
      _activeWebViewControllers.add(controller);
      _controllerContexts[controller] = context;
      _webViewController = controller;
      _mainContext = context;

      controller.addJavaScriptChannel(
        'AppBridgeChannel',
        onMessageReceived: (JavaScriptMessage message) {
          handleMessage(message.message);
        },
      );
    }
  }

  /// 注销 WebView 控制器
  void unregisterWebViewController(WebViewController controller) {
    _activeWebViewControllers.remove(controller);
    _controllerContexts.remove(controller);
    _webViewController = _activeWebViewControllers.isNotEmpty
        ? _activeWebViewControllers.last
        : null;
    if (_webViewController != null) {
      _mainContext = _controllerContexts[_webViewController];
    } else {
      _mainContext = null;
    }
  }

  // 应用方法通道
  MethodChannel? _appMethodChannel;

  // 获取应用方法通道
  MethodChannel? get methodChannel => _appMethodChannel;

  // 核心模块
  CoreModule? _coreModule;
  // 事件模块
  EventsModule? _eventsModule;
  // 应用模块
  AppModule? _appModule;
  // 导航模块
  NavModule? _navModule;
  // UI 模块
  UIModule? _uiModule;
  // 存储模块
  StorageModule? _storageModule;
  // 权限模块
  PermissionModule? _permissionModule;
  // 设备模块
  DeviceModule? _deviceModule;
  // 认证模块
  AuthModule? _authModule;
  // 支付模块
  PaymentModule? _paymentModule;
  // 下载模块
  DownloadModule? _downloadModule;
  // 深层链接模块
  DeepLinkModule? _deepLinkModule;
  // 实时活动模块
  LiveActivityModule? _liveActivityModule;
  // 视频模块
  VideoModule? _videoModule;
  // 小说模块
  NovelModule? _novelModule;
  // 漫画模块
  ComicsModule? _comicsModule;
  // 直播模块
  LiveModule? _liveModule;
  // 帖子模块
  PostModule? _postModule;

  /// 获取 UI 模块
  UIModule? get ui => _uiModule;

  /// 获取导航模块
  NavModule? get nav => _navModule;

  /// 获取设备模块
  DeviceModule? get device => _deviceModule;

  /// 获取事件模块
  EventsModule? get events => _eventsModule;

  /// 获取下载模块
  DownloadModule? get download => _downloadModule;

  /*
   * 触发应用更新
   */
  Future<BridgeResponse> triggerAppUpdateApply(String? downloadUrl) async {
    if (_onAppUpdateApply != null) {
      return await _onAppUpdateApply!(downloadUrl);
    }
    return BridgeResponse.error(-1, 'onAppUpdateApply handler not provided.');
  }

  /*
   * 更换应用图标
   */
  Future<bool?> appIcon({required String styleId}) async {
    return await AppbridgenewPlatform.instance.setAppIcon(styleId);
  }

  /*
   * 添加桌面快捷方式
   */
  Future<bool?> addShortcuts(String title, String url) async {
    return await AppbridgenewPlatform.instance.addShortcuts(title, url);
  }

  /*
   * 开始朗读
   */
  Future<Map<String, dynamic>> startReading(String text) async {
    return await AppbridgenewPlatform.instance.startReading(text);
  }

  /*
   * 检查更新
   */
  Future<Map<String, dynamic>> checkUpdate() async {
    return await AppbridgenewPlatform.instance.checkUpdate();
  }

  /*
   * 应用更新
   */
  Future<String?> applyUpdate(String? url, {String? downloadId}) async {
    return await AppbridgenewPlatform.instance
        .applyUpdate(url, downloadId: downloadId);
  }

  /*
   * 安装 APK
   */
  Future<bool?> apkInstall(String path) async {
    return await AppbridgenewPlatform.instance.apkInstall(path);
  }

  /*
   * 显示提醒
   */
  Future<void> alert(
      {String? title, required String message, String? okText}) async {
    return await AppbridgenewPlatform.instance
        .alert(title: title, message: message, okText: okText);
  }

  /*
   * 清除缓存
   */
  Future<bool?> clearCache(String? type) async {
    return await AppbridgenewPlatform.instance.clearCache(type);
  }

  /*
   * 初始化直播流（用于控制息屏等）
   */
  Future<dynamic> initLiveStream(String id, String url,
      {String? config}) async {
    return await AppbridgenewPlatform.instance
        .initLiveStream(id, url, config: config);
  }

  /*
   * 停止直播流（用于恢复息屏等）
   */
  Future<bool?> stopLiveStream(String id) async {
    return await AppbridgenewPlatform.instance.stopLiveStream(id);
  }

  /// 初始化 AppBridge
  Future<void> initialize({
    NavSetTitleCallback? onNavSetTitle,
    NavSetBarsCallback? onNavSetBars,
    NavReplaceCallback? onNavReplace,
    NavOpenCallback? onNavOpen,
    NavCloseCallback? onNavClose,
    OnAddShortcutCallback? onAddShortcut,
    OnAppIconCallback? onAppIcon,
    OnAppUpdateCheckCallback? onAppUpdateCheck,
    OnAppUpdateApplyCallback? onAppUpdateApply,
    OnAppLifecycleChangeCallback? onAppResume,
    OnAppLifecycleChangeCallback? onAppPause,
    OnNetworkChangeCallback? onNetworkChange,
    OnThemeChangeCallback? onThemeChange,
    OnScreenOrientationChangeCallback? onScreenOrientationChange,
    OnLocaleChangeCallback? onLocaleChange,
  }) async {
    _onNavSetTitle = onNavSetTitle;
    _onNavSetBars = onNavSetBars;
    _onNavReplace = onNavReplace;
    _onNavOpen = onNavOpen;
    _onNavClose = onNavClose;
    _onAddShortcut = onAddShortcut;
    _onAppIcon = onAppIcon;
    _onAppUpdateCheck = onAppUpdateCheck;
    _onAppUpdateApply = onAppUpdateApply;
    _onAppResumeCallback = onAppResume;
    _onAppPauseCallback = onAppPause;
    _onNetworkChangeCallback = onNetworkChange;
    _onThemeChangeCallback = onThemeChange;
    _onScreenOrientationChangeCallback = onScreenOrientationChange;
    _onLocaleChangeCallback = onLocaleChange;

    _coreModule?.updateCallbacks(
        onAddShortcut: _onAddShortcut, onAppIcon: _onAppIcon);
    _appModule?.updateCallbacks(
        onAppUpdateCheck: _onAppUpdateCheck,
        onAppUpdateApply: _onAppUpdateApply);

    Appbridgenew().setNovelReaderActive(false);

    _isReady = true;
    emitEvent('core.ready', {'ready': true});
  }

  // 获取主 BuildContext
  BuildContext? get mainContext => _mainContext;

  /// 处理来自 WebView 的消息
  Future<void> handleMessage(String message) async {
    final controller = currentWebViewController;
    if (controller == null) {
      return;
    }
    try {
      final data = jsonDecode(message) as Map<String, dynamic>;

      final method = data['method'] as String;
      final paramsRaw = data['params'];
      Map<String, dynamic> params;
      if (method == 'app.update.apply' && paramsRaw is String) {
        params = {'url': paramsRaw};
      } else if (paramsRaw is Map<String, dynamic>) {
        params = paramsRaw;
      } else if (paramsRaw is String) {
        params = {'name': paramsRaw};
      } else {
        params = {};
      }
      final messageId = data['messageId'] as String;
      BridgeResponse response;
      try {
        response = await _routeToModule(method, params);
      } catch (e) {
        response = BridgeResponse.error(-1, e.toString());
      }
      await _sendResponse(messageId, response);
    } catch (e) {}
  }

  /*
   * 将方法路由到相应的模块
   */
  Future<BridgeResponse> _routeToModule(
      String method, Map<String, dynamic> params) async {
    final parts = method.split('.');
    final module = parts[0];
    var action = parts.sublist(1).join('.');

    switch (module) {
      case 'core':
        return await _coreModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'CoreModule not initialized');
      case 'events':
        if (_eventsModule != null) {
          return await _eventsModule!
              .handleMethod(action, params, _mainContext);
        } else {
          return BridgeResponse.error(-1, 'EventsModule not initialized');
        }
      case 'app':
        return await _appModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'AppModule not initialized');
      case 'nav':
        return await _navModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'NavModule not initialized');
      case 'ui':
        return await _uiModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'UIModule not initialized');
      case 'storage':
        return await _storageModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'StorageModule not initialized');
      case 'permission':
        return await _permissionModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'PermissionModule not initialized');
      case 'device':
        return await _deviceModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'DeviceModule not initialized');
      case 'share':
        if (action == 'open') {
          await AppbridgenewPlatform.instance.shareOpen(
            text: params['text'],
            url: params['url'],
            image: params['image'],
            platforms: (params['platforms'] as List<dynamic>?)?.cast<String>(),
          );
          return BridgeResponse.success(true);
        } else if (action == 'copyLink') {
          await AppbridgenewPlatform.instance.shareCopyLink(params['url']);
          return BridgeResponse.success(true);
        }
        return BridgeResponse.error(-1, 'Unknown share action');
      case 'clipboard':
        if (action == 'get') {
          final text = await AppbridgenewPlatform.instance.clipboardGet();
          return BridgeResponse.success(text);
        } else if (action == 'set') {
          await AppbridgenewPlatform.instance.clipboardSet(params['text']);
          return BridgeResponse.success(true);
        }
        return BridgeResponse.error(-1, 'Unknown clipboard action');
      case 'notifications':
        if (action == 'showLocal') {
          await AppbridgenewPlatform.instance.showLocalNotification(params);
          return BridgeResponse.success(true);
        } else if (action == 'check') {
          final bool isGranted = await AppbridgenewPlatform.instance
              .permissionCheck('notifications');
          return BridgeResponse.success(isGranted);
        } else if (action == 'request') {
          final bool isGranted = await AppbridgenewPlatform.instance
              .permissionRequest('notifications');
          return BridgeResponse.success(isGranted);
        }
        return BridgeResponse.error(-1, 'Unknown notifications action');
      case 'auth':
        return await _authModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'AuthModule not initialized');
      case 'payment':
        return await _paymentModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'PaymentModule not initialized');
      case 'download':
        return await _downloadModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'DownloadModule not initialized');
      case 'apk':
        return await _downloadModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'DownloadModule not initialized');
      case 'cache':
        return await _downloadModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'DownloadModule not initialized');
      case 'appstore':
        if (action == 'open') {
          await AppbridgenewPlatform.instance
              .appstoreOpen(appId: params['appId']);
          return BridgeResponse.success(true);
        } else if (action == 'search') {
          await AppbridgenewPlatform.instance
              .appstoreSearch(keyword: params['keyword']);
          return BridgeResponse.success(true);
        }
        return BridgeResponse.error(-1, 'Unknown appstore action');
      case 'deeplink':
        return await _deepLinkModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'DeepLinkModule not initialized');
      case 'liveActivity':
        return await _liveActivityModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'LiveActivityModule not initialized');
      case 'testflight':
        if (action == 'open') {
          await AppbridgenewPlatform.instance
              .testflightOpen(inviteUrl: params['inviteUrl']);
          return BridgeResponse.success(true);
        }
        return BridgeResponse.error(-1, 'Unknown testflight action');
      case 'video':
        return await _videoModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'VideoModule not initialized');
      case 'novel':
        return await _novelModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'NovelModule not initialized');
      case 'comics':
        return await _comicsModule?.handleMethod(
                action, params, _mainContext) ??
            BridgeResponse.error(-1, 'ComicsModule not initialized');
      case 'live':
        if (action == 'showLiveRoleSelection') {
          return await _liveModule?.showLiveRoleSelection(_mainContext) ??
              BridgeResponse.error(
                  -1, 'LiveModule not initialized or context not available');
        }
        return await _liveModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'LiveModule not initialized');
      case 'post':
        return await _postModule?.handleMethod(action, params, _mainContext) ??
            BridgeResponse.error(-1, 'PostModule not initialized');
      default:
        return BridgeResponse.error(-1, 'Unknown module: $module');
    }
  }

  /*
   * 向 WebView 发送响应
   */
  Future<void> _sendResponse(String messageId, BridgeResponse response) async {
    final controller = currentWebViewController;
    if (controller != null) {
      try {
        final responsePayload = {
          'type': 'bridge_response',
          'messageId': messageId,
          'response': {
            'code': response.code,
            'data': response.data,
            'msg': response.msg,
          },
        };
        final jsCode = """
                              window.dispatchEvent(new MessageEvent('message', { data: ${jsonEncode(responsePayload)} }));
                            """;
        await controller.runJavaScript(jsCode);
      } catch (e) {}
    }
  }

  /// 向 WebView 发送事件
  Future<void> emitEvent(String event, dynamic payload) async {
    if (event.startsWith('book.') && _isNovelReaderActive) {
      final eventData = {'event': event, 'payload': payload};
      _novelEventBuffer.add(eventData);
      return;
    }

    _internalEventController.add({'event': event, 'payload': payload});
    final controller = currentWebViewController;
    if (controller != null) {
      try {
        final eventPayload = {
          'type': 'bridge_event',
          'event': event,
          'data': payload,
        };
        final jsCode = """
          window.dispatchEvent(new MessageEvent('message', { data: ${jsonEncode(eventPayload)} }));
        """;

        await controller.runJavaScript(jsCode);
      } catch (e) {}
    } else {}
  }

  // AppBridge 是否准备就绪
  bool get isReady => _isReady;

  /// 销毁 AppBridge
  void dispose() {
    _activeWebViewControllers.clear();
    _webViewController = null;
    _isReady = false;
  }

  /// 调用模块方法
  Future<BridgeResponse> callModuleMethod(
      String method, Map<String, dynamic> params) async {
    return await _routeToModule(method, params);
  }

  /// 获取平台版本
  Future<String?> getPlatformVersion() {
    return AppbridgenewPlatform.instance.getPlatformVersion();
  }

  /// 获取应用状态
  Future<Map<String, dynamic>> getStatus() async {
    return await AppbridgenewPlatform.instance.getStatus();
  }

  /// 刷新小说事件缓冲区
  Future<void> flushNovelEventBuffer() async {
    final controller = currentWebViewController;
    if (controller != null) {
      if (_novelEventBuffer.isNotEmpty) {
        final eventsJsonString = jsonEncode(_novelEventBuffer);
        final jsCode =
            "window.AppBridgeH5.processBufferedNovelEvents(${jsonEncode(eventsJsonString)});";
        const int maxAttempts = 20;
        const Duration delay = Duration(milliseconds: 200);
        for (int i = 0; i < maxAttempts; i++) {
          try {
            final result = await controller.runJavaScriptReturningResult(
                "typeof window.AppBridgeH5 !== 'undefined' && typeof window.AppBridgeH5.processBufferedNovelEvents === 'function'");
            final isFunctionDefined = result.toString();

            if (isFunctionDefined == 'true') {
              await controller.runJavaScript(jsCode);
              _novelEventBuffer.clear();
              return;
            } else {
              await Future.delayed(delay);
            }
          } catch (e) {
            await Future.delayed(delay);
          }
        }
        _novelEventBuffer.clear();
      } else {}
    } else {}
  }

  /// 通知小说阅读器已关闭
  void notifyNovelReaderDismissed() {
    _isNovelReaderActive = false;
    flushNovelEventBuffer();
  }

  /// 设置小说阅读器的活动状态
  void setNovelReaderActive(bool active) {
    _isNovelReaderActive = active;
  }
}
