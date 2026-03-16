import 'package:flutter/src/widgets/framework.dart';
import 'package:flutter/src/widgets/navigator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appbridgenewplus/appbridgenew.dart';
import 'package:appbridgenewplus/appbridgenew_platform_interface.dart';
import 'package:appbridgenewplus/appbridgenew_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockAppbridgenewPlatform
    with MockPlatformInterfaceMixin
    implements AppbridgenewPlatform {
  @override
  Future<String?> getPlatformVersion() => Future.value('42');

  @override
  late GlobalKey<NavigatorState> navigatorKey;

  @override
  Future<Map<String, dynamic>> actionSheet(
      {String? title, required List<Map<String, dynamic>> items}) {
    // TODO: implement actionSheet
    throw UnimplementedError();
  }

  @override
  Future<bool?> addBookmark(String id, Map<String, dynamic> bookmark) {
    // TODO: implement addBookmark
    throw UnimplementedError();
  }

  @override
  Future<bool?> addComicBookmark(String id, Map<String, dynamic> bookmark) {
    // TODO: implement addComicBookmark
    throw UnimplementedError();
  }

  @override
  Future<bool?> addShortcuts(String title, String url) {
    // TODO: implement addShortcuts
    throw UnimplementedError();
  }

  @override
  Future<void> alert({String? title, required String message, String? okText}) {
    // TODO: implement alert
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> apkDownload(
      {required String url,
      String? id,
      String? saveToDir,
      Map<String, String>? headers}) {
    // TODO: implement apkDownload
    throw UnimplementedError();
  }

  @override
  Future<bool?> apkInstall(String path) {
    // TODO: implement apkInstall
    throw UnimplementedError();
  }

  @override
  Future<bool?> apkIsInstalled(String packageName) {
    // TODO: implement apkIsInstalled
    throw UnimplementedError();
  }

  @override
  Future<bool?> apkOpen(String packageName,
      {String? scheme, Map<String, dynamic>? params}) {
    // TODO: implement apkOpen
    throw UnimplementedError();
  }

  @override
  Future<String?> applyUpdate(String? url, {String? downloadId}) {
    // TODO: implement applyUpdate
    throw UnimplementedError();
  }

  @override
  Future<void> appstoreOpen({required String appId}) {
    // TODO: implement appstoreOpen
    throw UnimplementedError();
  }

  @override
  Future<void> appstoreSearch({required String keyword}) {
    // TODO: implement appstoreSearch
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> cacheGetSize() {
    // TODO: implement cacheGetSize
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> checkM3u8CacheStatus({required String url}) {
    // TODO: implement checkM3u8CacheStatus
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> checkUpdate() {
    // TODO: implement checkUpdate
    throw UnimplementedError();
  }

  @override
  Future<bool?> clearCache(String? type) {
    // TODO: implement clearCache
    throw UnimplementedError();
  }

  @override
  Future<bool?> clearImageCache() {
    // TODO: implement clearImageCache
    throw UnimplementedError();
  }

  @override
  Future<bool?> clearWebViewData() {
    // TODO: implement clearWebViewData
    throw UnimplementedError();
  }

  @override
  Future<String?> clipboardGet() {
    // TODO: implement clipboardGet
    throw UnimplementedError();
  }

  @override
  Future<bool?> clipboardSet(String text) {
    // TODO: implement clipboardSet
    throw UnimplementedError();
  }

  @override
  Future<void> close({int? steps}) {
    // TODO: implement close
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> confirm(
      {String? title,
      required String message,
      String? okText,
      String? cancelText}) {
    // TODO: implement confirm
    throw UnimplementedError();
  }

  @override
  Future<void> downloadCancel(String id) {
    // TODO: implement downloadCancel
    throw UnimplementedError();
  }

  @override
  Future<String?> downloadGetDefaultDir() {
    // TODO: implement downloadGetDefaultDir
    throw UnimplementedError();
  }

  @override
  Future<String?> downloadGetFilePath(String id) {
    // TODO: implement downloadGetFilePath
    throw UnimplementedError();
  }

  @override
  Future<List<Map<String, dynamic>>> downloadList() {
    // TODO: implement downloadList
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8(
      {required String url,
      String? id,
      String? saveToDir,
      int? tsConcurrency,
      Map<String, String>? headers,
      int? duration,
      bool? checkThumbnailCache}) {
    // TODO: implement downloadM3u8
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8Cancel(String id) {
    // TODO: implement downloadM3u8Cancel
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8Pause(String id) {
    // TODO: implement downloadM3u8Pause
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8Resume(String id) {
    // TODO: implement downloadM3u8Resume
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8Status(String id) {
    // TODO: implement downloadM3u8Status
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8ToMp4(
      {required String url,
      String? id,
      String? saveToDir,
      Map<String, String>? headers}) {
    // TODO: implement downloadM3u8ToMp4
    throw UnimplementedError();
  }

  @override
  Future<void> downloadPause(String id) {
    // TODO: implement downloadPause
    throw UnimplementedError();
  }

  @override
  Future<void> downloadResume(String id) {
    // TODO: implement downloadResume
    throw UnimplementedError();
  }

  @override
  Future<bool?> downloadSetDefaultDir(String path) {
    // TODO: implement downloadSetDefaultDir
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> downloadStart(
      {required String url,
      String? id,
      String? fileName,
      Map<String, String>? headers,
      String? saveTo}) {
    // TODO: implement downloadStart
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> downloadStatus(String id) {
    // TODO: implement downloadStatus
    throw UnimplementedError();
  }

  @override
  Future<bool?> enterPipMode(String videoId) {
    // TODO: implement enterPipMode
    throw UnimplementedError();
  }

  @override
  Future<void> exitApp() {
    // TODO: implement exitApp
    throw UnimplementedError();
  }

  @override
  Future<bool?> exitPipMode(String videoId) {
    // TODO: implement exitPipMode
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getBattery() {
    // TODO: implement getBattery
    throw UnimplementedError();
  }

  @override
  Future<List<String>> getCapabilities() {
    // TODO: implement getCapabilities
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getCpuInfo() {
    // TODO: implement getCpuInfo
    throw UnimplementedError();
  }

  @override
  Future<String?> getDownloadSpeed(String id) {
    // TODO: implement getDownloadSpeed
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getEnv() {
    // TODO: implement getEnv
    throw UnimplementedError();
  }

  @override
  Future<int?> getImageCacheSize() {
    // TODO: implement getImageCacheSize
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getInfo() {
    // TODO: implement getInfo
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getInstallationIds() {
    // TODO: implement getInstallationIds
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getMemoryInfo() {
    // TODO: implement getMemoryInfo
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getStatus() {
    // TODO: implement getStatus
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getStorageInfo() {
    // TODO: implement getStorageInfo
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getToken() {
    // TODO: implement getToken
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getVersion() {
    // TODO: implement getVersion
    throw UnimplementedError();
  }

  @override
  Future<List<VideoTrack>> getVideoTracks(String playerId) {
    // TODO: implement getVideoTracks
    throw UnimplementedError();
  }

  @override
  Future<int?> getWebViewCacheSize() {
    // TODO: implement getWebViewCacheSize
    throw UnimplementedError();
  }

  @override
  Future<void> haptics(String style) {
    // TODO: implement haptics
    throw UnimplementedError();
  }

  @override
  Future<bool> hasMethod(String path) {
    // TODO: implement hasMethod
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> initLiveStream(String id, String url,
      {String? config}) {
    // TODO: implement initLiveStream
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> initNovelReader(String id, String url,
      {String? title}) {
    // TODO: implement initNovelReader
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> initVideoPlayer(String id, String url,
      {String? title}) {
    // TODO: implement initVideoPlayer
    throw UnimplementedError();
  }

  @override
  Future<bool?> isLowMemory() {
    // TODO: implement isLowMemory
    throw UnimplementedError();
  }

  @override
  Future<bool?> isNetworkRestricted() {
    // TODO: implement isNetworkRestricted
    throw UnimplementedError();
  }

  @override
  Future<bool?> isVpnEnabled() {
    // TODO: implement isVpnEnabled
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> loading({required bool visible, String? text}) {
    // TODO: implement loading
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> makePayment(
      String productId, String payType, Map<String, dynamic> paymentDetails) {
    // TODO: implement makePayment
    throw UnimplementedError();
  }

  @override
  Future<void> minimizeApp() {
    // TODO: implement minimizeApp
    throw UnimplementedError();
  }

  @override
  Future<bool?> muteLiveStream(String id, bool muted) {
    // TODO: implement muteLiveStream
    throw UnimplementedError();
  }

  @override
  Future<void> notifyNovelReaderDismissed() {
    // TODO: implement notifyNovelReaderDismissed
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> open(
      {required String url,
      String? title,
      bool? animated,
      bool? modal,
      bool? inExternal}) {
    // TODO: implement open
    throw UnimplementedError();
  }

  @override
  Future<bool?> openContent(String module, String id, String url,
      {String? title}) {
    // TODO: implement openContent
    throw UnimplementedError();
  }

  @override
  Future<bool?> openDeepLink(String url) {
    // TODO: implement openDeepLink
    throw UnimplementedError();
  }

  @override
  Future<void> openSystemSettings(String? section) {
    // TODO: implement openSystemSettings
    throw UnimplementedError();
  }

  @override
  Future<void> openVpnSettings() {
    // TODO: implement openVpnSettings
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>?> parseDeepLink({String? url}) {
    // TODO: implement parseDeepLink
    throw UnimplementedError();
  }

  @override
  Future<bool?> pauseLiveStream(String id) {
    // TODO: implement pauseLiveStream
    throw UnimplementedError();
  }

  @override
  Future<bool?> pauseVideo(String id) {
    // TODO: implement pauseVideo
    throw UnimplementedError();
  }

  @override
  Future<bool> permissionCheck(String name) {
    // TODO: implement permissionCheck
    throw UnimplementedError();
  }

  @override
  Future<bool> permissionEnsure(String name, Function action) {
    // TODO: implement permissionEnsure
    throw UnimplementedError();
  }

  @override
  Future<bool> permissionRequest(String name) {
    // TODO: implement permissionRequest
    throw UnimplementedError();
  }

  @override
  Future<bool?> playLiveStream(String id) {
    // TODO: implement playLiveStream
    throw UnimplementedError();
  }

  @override
  Future<bool?> playVideo(String id) {
    // TODO: implement playVideo
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> ready() {
    // TODO: implement ready
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> refreshToken() {
    // TODO: implement refreshToken
    throw UnimplementedError();
  }

  @override
  Future<bool?> removeBookmark(String id, String bookmarkId) {
    // TODO: implement removeBookmark
    throw UnimplementedError();
  }

  @override
  Future<bool?> removeComicBookmark(String id, String bookmarkId) {
    // TODO: implement removeComicBookmark
    throw UnimplementedError();
  }

  @override
  Future<void> replace({required String url}) {
    // TODO: implement replace
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> safeArea() {
    // TODO: implement safeArea
    throw UnimplementedError();
  }

  @override
  Future<bool?> seekVideo(String id, int positionMs) {
    // TODO: implement seekVideo
    throw UnimplementedError();
  }

  @override
  Future<bool?> sendChatMessage(String id, String message) {
    // TODO: implement sendChatMessage
    throw UnimplementedError();
  }

  @override
  Future<bool?> sendGift(String id, String giftId, int count) {
    // TODO: implement sendGift
    throw UnimplementedError();
  }

  @override
  Future<bool?> setAppIcon(String? styleId) {
    // TODO: implement setAppIcon
    throw UnimplementedError();
  }

  @override
  Future<void> setBars({bool? hidden, String? color, String? style}) {
    // TODO: implement setBars
    throw UnimplementedError();
  }

  @override
  Future<bool?> setComicTheme(String id, String theme) {
    // TODO: implement setComicTheme
    throw UnimplementedError();
  }

  @override
  Future<bool?> setFontSize(String id, double size) {
    // TODO: implement setFontSize
    throw UnimplementedError();
  }

  @override
  Future<bool?> setPlaybackRate(String id, double rate) {
    // TODO: implement setPlaybackRate
    throw UnimplementedError();
  }

  @override
  Future<void> setSelectedVideoTrack(String playerId, VideoTrack track) {
    // TODO: implement setSelectedVideoTrack
    throw UnimplementedError();
  }

  @override
  Future<bool?> setTheme(String id, String theme) {
    // TODO: implement setTheme
    throw UnimplementedError();
  }

  @override
  Future<void> setTitle(String title, {String? subtitle}) {
    // TODO: implement setTitle
    throw UnimplementedError();
  }

  @override
  Future<bool?> setVolume(String id, double volume) {
    // TODO: implement setVolume
    throw UnimplementedError();
  }

  @override
  Future<void> shareCopyLink(String url) {
    // TODO: implement shareCopyLink
    throw UnimplementedError();
  }

  @override
  Future<void> shareOpen(
      {String? text, String? url, String? image, List<String>? platforms}) {
    // TODO: implement shareOpen
    throw UnimplementedError();
  }

  @override
  Future<void> shareWithPlatforms(
      {String? text, String? url, String? image, List<String>? platforms}) {
    // TODO: implement shareWithPlatforms
    throw UnimplementedError();
  }

  @override
  Future<void> showLocalNotification(Map<String, dynamic> params) {
    // TODO: implement showLocalNotification
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> startLiveActivity(Map<String, dynamic> params) {
    // TODO: implement startLiveActivity
    throw UnimplementedError();
  }

  @override
  Future<bool?> startLiveStream(String id) {
    // TODO: implement startLiveStream
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> startReading(String text) {
    // TODO: implement startReading
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> stopLiveActivity(Map<String, dynamic> params) {
    // TODO: implement stopLiveActivity
    throw UnimplementedError();
  }

  @override
  Future<bool?> stopLiveStream(String id) {
    // TODO: implement stopLiveStream
    throw UnimplementedError();
  }

  @override
  Future<bool?> stopVideo(String id) {
    // TODO: implement stopVideo
    throw UnimplementedError();
  }

  @override
  Future<bool?> storageClear({String? scope}) {
    // TODO: implement storageClear
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>?> storageGet(String key) {
    // TODO: implement storageGet
    throw UnimplementedError();
  }

  @override
  Future<bool?> storageRemove(String key) {
    // TODO: implement storageRemove
    throw UnimplementedError();
  }

  @override
  Future<bool?> storageSet(String key, value, {int? ttlSec}) {
    // TODO: implement storageSet
    throw UnimplementedError();
  }

  @override
  Future<void> testflightOpen({required String inviteUrl}) {
    // TODO: implement testflightOpen
    throw UnimplementedError();
  }

  @override
  Future<void> toast(String text, {int? duration}) {
    // TODO: implement toast
    throw UnimplementedError();
  }

  @override
  Future<bool?> turnComicPage(String id, String direction) {
    // TODO: implement turnComicPage
    throw UnimplementedError();
  }

  @override
  Future<bool?> turnPage(String id, String direction) {
    // TODO: implement turnPage
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> updateLiveActivity(Map<String, dynamic> params) {
    // TODO: implement updateLiveActivity
    throw UnimplementedError();
  }
}

void main() {
  final AppbridgenewPlatform initialPlatform = AppbridgenewPlatform.instance;

  test('$MethodChannelAppbridgenew is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelAppbridgenew>());
  });

  test('getPlatformVersion', () async {
    Appbridgenew appbridgenewPlugin = Appbridgenew();
    MockAppbridgenewPlatform fakePlatform = MockAppbridgenewPlatform();
    AppbridgenewPlatform.instance = fakePlatform;

    expect(await appbridgenewPlugin.getPlatformVersion(), '42');
  });
}
