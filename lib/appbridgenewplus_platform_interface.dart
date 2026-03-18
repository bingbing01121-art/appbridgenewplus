import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:flutter/material.dart';
import 'appbridgenewplus_method_channel.dart';

/*
 * AppBridge 平台接口
 */
/// 该文件定义了 AppBridgeNew 插件的平台接口，
/// 确保所有 Flutter 模块通过此接口与原生代码进行通信，
/// 以实现跨平台的功能调用和事件处理。
abstract class AppbridgenewPlatform extends PlatformInterface {
  /*
   * AppbridgenewPlatform 构造函数
   */
  AppbridgenewPlatform() : super(token: _token);

  static final Object _token = Object();

  // AppbridgenewPlatform 的默认实例。
  static AppbridgenewPlatform _instance = MethodChannelAppbridgenew();

  // 要使用的 [AppbridgePlatform] 的默认实例。
  // Defaults to [MethodChannelAppbridge].
  static AppbridgenewPlatform get instance => _instance;

  // 要使用的 [AppbridgenewPlatform] 的默认实例。
  // Defaults to [MethodChannelAppbridgenew].
  static set instance(AppbridgenewPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  // 导航器键
  GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  // 获取平台版本
  Future<String?> getPlatformVersion();

  // 打开系统设置
  Future<void> openSystemSettings(String? section);

  // 获取环境信息
  Future<Map<String, dynamic>> getEnv();

  // VPN 是否启用
  Future<bool?> isVpnEnabled();
  // 网络是否受限
  Future<bool?> isNetworkRestricted();

  // 设置 VPN
  Future<Map<String, dynamic>> setVpn(bool on, Map<String, dynamic>? config) {
    throw UnimplementedError('setVpn() has not been implemented.');
  }

  // 是否存在该方法
  Future<bool> hasMethod(String path);

  // 获取能力列表
  Future<List<String>> getCapabilities();

  // 准备就绪
  Future<Map<String, dynamic>> ready();

  // 获取版本信息
  Future<Map<String, dynamic>> getVersion();

  // 打开 VPN 设置
  Future<void> openVpnSettings();

  // 添加快捷方式
  Future<bool?> addShortcuts(String title, String url);

  // 设置应用图标
  Future<bool?> setAppIcon(String? styleId);

  // 退出应用
  Future<void> exitApp();

  // 最小化应用
  Future<void> minimizeApp();

  // 设置标题
  Future<void> setTitle(String title, {String? subtitle});

  // 设置状态栏和导航栏
  Future<void> setBars({bool? hidden, String? color, String? style});

  // 打开新页面
  Future<Map<String, dynamic>> open(
      {required String url,
      String? title,
      bool? animated,
      bool? modal,
      bool? inExternal});

  // 关闭页面
  Future<void> close({int? steps});

  // 替换页面
  Future<void> replace({required String url});

  // 显示 Toast
  Future<void> toast(String text, {int? duration});

  // 显示提醒框
  Future<void> alert({String? title, required String message, String? okText});

  // 显示确认框
  Future<Map<String, dynamic>> confirm(
      {String? title,
      required String message,
      String? okText,
      String? cancelText});

  // 显示动作表
  Future<Map<String, dynamic>> actionSheet(
      {String? title, required List<Map<String, dynamic>> items});

  // 显示加载中
  Future<Map<String, dynamic>> loading({required bool visible, String? text});

  // 触发触觉反馈
  Future<void> haptics(String style);

  // 获取安全区域
  Future<Map<String, dynamic>> safeArea();

  // 从存储中获取值
  Future<Map<String, dynamic>?> storageGet(String key);

  // 将值设置到存储中
  Future<bool?> storageSet(String key, dynamic value, {int? ttlSec});

  // 从存储中移除值
  Future<bool?> storageRemove(String key);

  // 清除存储
  Future<bool?> storageClear({String? scope});

  // 检查权限
  Future<bool> permissionCheck(String name);

  // 请求权限
  Future<bool> permissionRequest(String name);

  // 确保权限
  Future<bool> permissionEnsure(String name, Function action);

  // 获取设备信息
  Future<Map<String, dynamic>> getInfo();

  // 获取电池信息
  Future<Map<String, dynamic>> getBattery();

  // 获取存储信息
  Future<Map<String, dynamic>> getStorageInfo();

  // 获取内存信息
  Future<Map<String, dynamic>> getMemoryInfo();

  // 获取 CPU 信息
  Future<Map<String, dynamic>> getCpuInfo();

  // 获取安装 ID
  Future<Map<String, dynamic>> getInstallationIds();

  // 是否内存不足
  Future<bool?> isLowMemory();

  // 获取令牌
  Future<Map<String, dynamic>> getToken();

  // 刷新令牌
  Future<Map<String, dynamic>> refreshToken();

  // 分享
  Future<void> shareOpen(
      {String? text, String? url, String? image, List<String>? platforms});

  // 使用平台分享
  Future<void> shareWithPlatforms(
      {String? text, String? url, String? image, List<String>? platforms});

  // 复制链接
  Future<void> shareCopyLink(String url);

  // 获取剪贴板内容
  Future<String?> clipboardGet();

  // 设置剪贴板内容
  Future<bool?> clipboardSet(String text);

  // 发起支付
  Future<Map<String, dynamic>> makePayment(
      String productId, String payType, Map<String, dynamic> paymentDetails);

  // 开始下载
  Future<Map<String, dynamic>> downloadStart(
      {required String url,
      String? id,
      String? fileName,
      Map<String, String>? headers,
      String? saveTo});

  // 暂停下载
  Future<void> downloadPause(String id);

  // 继续下载
  Future<void> downloadResume(String id);

  // 取消下载
  Future<void> downloadCancel(String id);

  // 获取下载状态
  Future<Map<String, dynamic>> downloadStatus(String id);

  // 获取下载速度
  Future<String?> getDownloadSpeed(String id);

  // 获取下载列表
  Future<List<Map<String, dynamic>>> downloadList();

  // 下载 m3u8
  Future<Map<String, dynamic>> downloadM3u8(
      {required String url,
      String? id,
      String? saveToDir,
      int? tsConcurrency,
      Map<String, String>? headers,
      int? duration,
      bool? checkThumbnailCache});

  // 暂停 m3u8 下载
  Future<Map<String, dynamic>> downloadM3u8Pause(String id);

  // 继续 m3u8 下载
  Future<Map<String, dynamic>> downloadM3u8Resume(String id);

  // 取消 m3u8 下载
  Future<Map<String, dynamic>> downloadM3u8Cancel(String id);

  // 获取 m3u8 下载状态
  Future<Map<String, dynamic>> downloadM3u8Status(String id);

  // 检查 m3u8 缓存状态
  Future<Map<String, dynamic>> checkM3u8CacheStatus({required String url});

  // 将 m3u8 转换为 mp4
  Future<Map<String, dynamic>> downloadM3u8ToMp4(
      {required String url,
      String? id,
      String? saveToDir,
      Map<String, String>? headers});

  // 获取默认下载目录
  Future<String?> downloadGetDefaultDir();

  // 设置默认下载目录
  Future<bool?> downloadSetDefaultDir(String path);

  // 获取下载文件路径
  Future<String?> downloadGetFilePath(String id);

  // 下载 APK
  Future<Map<String, dynamic>> apkDownload(
      {required String url,
      String? id,
      String? saveToDir,
      Map<String, String>? headers});

  // 安装 APK
  Future<bool?> apkInstall(String path);

  // 打开 APK
  Future<bool?> apkOpen(String packageName,
      {String? scheme, Map<String, dynamic>? params});

  // APK 是否已安装
  Future<bool?> apkIsInstalled(String packageName);

  // 获取缓存大小
  Future<Map<String, dynamic>> cacheGetSize();

  // 获取 WebView 缓存大小
  Future<int?> getWebViewCacheSize();

  // 获取图片缓存大小
  Future<int?> getImageCacheSize();

  // 清除 WebView 数据
  Future<bool?> clearWebViewData();
  // 清除图片缓存
  Future<bool?> clearImageCache();

  // 清除缓存
  Future<bool?> clearCache(String? type);

  // 检查更新
  Future<Map<String, dynamic>> checkUpdate();

  // 应用更新
  Future<String?> applyUpdate(String? url, {String? downloadId});

  // 获取应用状态
  Future<Map<String, dynamic>> getStatus();

  // 显示本地通知
  Future<void> showLocalNotification(Map<String, dynamic> params) {
    throw UnimplementedError(
        'showLocalNotification() has not been implemented.');
  }

  // 打开 AppStore
  Future<void> appstoreOpen({required String appId}) {
    throw UnimplementedError('appstoreOpen() has not been implemented.');
  }

  // 搜索 AppStore
  Future<void> appstoreSearch({required String keyword}) {
    throw UnimplementedError('appstoreSearch() has not been implemented.');
  }

  // 打开 TestFlight
  Future<void> testflightOpen({required String inviteUrl}) {
    throw UnimplementedError('testflightOpen() has not been implemented.');
  }

  // 打开深层链接
  Future<bool?> openDeepLink(String url);

  // 解析深层链接
  Future<Map<String, dynamic>?> parseDeepLink({String? url});

  // 开始实时活动
  Future<Map<String, dynamic>> startLiveActivity(Map<String, dynamic> params);

  // 更新实时活动
  Future<Map<String, dynamic>> updateLiveActivity(Map<String, dynamic> params);

  // 停止实时活动
  Future<Map<String, dynamic>> stopLiveActivity(Map<String, dynamic> params);

  // 初始化视频播放器
  Future<Map<String, dynamic>> initVideoPlayer(String id, String url,
      {String? title});

  // 播放视频
  Future<bool?> playVideo(String id);

  // 暂停视频
  Future<bool?> pauseVideo(String id);

  // 跳转视频
  Future<bool?> seekVideo(String id, int positionMs);

  // 停止视频
  Future<bool?> stopVideo(String id);

  // 设置音量
  Future<bool?> setVolume(String id, double volume);

  // 设置播放速率
  Future<bool?> setPlaybackRate(String id, double rate);

  // 获取视频轨道
  Future<List<VideoTrack>> getVideoTracks(String playerId);

  // 设置选定的视频轨道
  Future<void> setSelectedVideoTrack(String playerId, VideoTrack track);

  // 进入画中画模式
  Future<bool?> enterPipMode(String videoId);

  // 退出画中画模式
  Future<bool?> exitPipMode(String videoId);

  // 初始化小说阅读器
  Future<Map<String, dynamic>> initNovelReader(String id, String url,
      {String? title});
  // 通知小说阅读器已关闭
  Future<void> notifyNovelReaderDismissed();
  // 开始阅读
  Future<Map<String, dynamic>> startReading(String text);

  // 翻页
  Future<bool?> turnPage(String id, String direction) {
    throw UnimplementedError('turnPage() has not been implemented.');
  }

  // 设置字号
  Future<bool?> setFontSize(String id, double size) {
    throw UnimplementedError('setFontSize() has not been implemented.');
  }

  // 设置主题
  Future<bool?> setTheme(String id, String theme) {
    throw UnimplementedError('setTheme() has not been implemented.');
  }

  // 添加书签
  Future<bool?> addBookmark(String id, Map<String, dynamic> bookmark) {
    throw UnimplementedError('addBookmark() has not been implemented.');
  }

  // 移除书签
  Future<bool?> removeBookmark(String id, String bookmarkId) {
    throw UnimplementedError('removeBookmark() has not been implemented.');
  }

  // 翻漫画页
  Future<bool?> turnComicPage(String id, String direction) {
    throw UnimplementedError('turnComicPage() has not been implemented.');
  }

  // 设置漫画主题
  Future<bool?> setComicTheme(String id, String theme) {
    throw UnimplementedError('setComicTheme() has not been implemented.');
  }

  // 添加漫画书签
  Future<bool?> addComicBookmark(String id, Map<String, dynamic> bookmark) {
    throw UnimplementedError('addComicBookmark() has not been implemented.');
  }

  // 移除漫画书签
  Future<bool?> removeComicBookmark(String id, String bookmarkId) {
    throw UnimplementedError('removeComicBookmark() has not been implemented.');
  }

  // 初始化漫画阅读器
  Future<Map<String, dynamic>> initComicReader(String id, String url,
      {String? title}) {
    throw UnimplementedError('initComicReader() has not been implemented.');
  }

  // 初始化直播流
  Future<Map<String, dynamic>> initLiveStream(String id, String url,
      {String? config});

  // 开始直播流
  Future<bool?> startLiveStream(String id);

  // 停止直播流
  Future<bool?> stopLiveStream(String id);

  // 播放直播流
  Future<bool?> playLiveStream(String id);

  // 暂停直播流
  Future<bool?> pauseLiveStream(String id);

  // 静音直播流
  Future<bool?> muteLiveStream(String id, bool muted);

  // 发送聊天消息
  Future<bool?> sendChatMessage(String id, String message);

  // 发送礼物
  Future<bool?> sendGift(String id, String giftId, int count);

  // 打开内容
  Future<bool?> openContent(String module, String id, String url,
      {String? title});
}

/*
 * 表示视频流的可用视频轨道（质量）。
 */
@immutable
class VideoTrack {
  /*
   * VideoTrack 构造函数
   */
  const VideoTrack({
    required this.id,
    this.width,
    this.height,
    this.bitrate,
    this.label,
    this.isSelected = false,
  });

  // 轨道的唯一标识符。
  final String id;

  // 视频轨道的宽度（以像素为单位）。
  final int? width;

  // 视频轨道的高度（以像素为单位）。
  final int? height;

  // 视频轨道的比特率（以比特/秒为单位）。
  final int? bitrate;

  // 轨道的人类可读标签。
  final String? label;

  // 此轨道当前是否被选中。
  final bool isSelected;

  /*
   * 从 JSON 创建 VideoTrack。
   */
  factory VideoTrack.fromJson(Map<String, dynamic> json) {
    return VideoTrack(
      id: json['id'] as String,
      width: json['width'] as int?,
      height: json['height'] as int?,
      bitrate: json['bitrate'] as int?,
      label: json['label'] as String?,
      isSelected: json['isSelected'] as bool? ?? false,
    );
  }

  /*
   * 将 VideoTrack 转换为 JSON。
   */
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'width': width,
      'height': height,
      'bitrate': bitrate,
      'label': label,
      'isSelected': isSelected,
    };
  }

  @override
  // 运算符 ==
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VideoTrack &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          width == other.width &&
          height == other.height &&
          bitrate == other.bitrate &&
          label == other.label &&
          isSelected == other.isSelected;

  @override
  // 哈希码
  int get hashCode =>
      Object.hash(id, width, height, bitrate, label, isSelected);
}
