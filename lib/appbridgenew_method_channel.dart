/// 该文件提供了 [AppbridgenewPlatform] 的 MethodChannel 实现。
/// 它负责 Flutter 应用程序与原生平台（Android/iOS）之间的具体通信，
/// 通过方法通道处理 H5 页面发出的功能请求，并接收原生平台的回调事件。
///
/// 核心功能包括：
/// - 处理本地通知的显示和响应。
/// - 获取平台和设备信息。
/// - 执行应用生命周期操作（如退出、最小化）。
/// - 管理导航（打开/关闭/替换页面）。
/// - 提供 UI 交互（如 Toast、Alert、ActionSheet）。
/// - 实现持久化存储和缓存管理。
/// - 管理权限请求。
/// - 处理文件下载（包括 M3U8 视频）。
/// - APK 下载和安装。
/// - DeepLink 处理。
/// - Live Activity 管理。
/// - 视频、小说、漫画、帖子和直播模块的功能实现。
import 'package:appbridgenewplus/src/ui/video_player_page.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:share_plus/share_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'dart:io' as io;
import 'dart:convert';

import 'package:fluttertoast/fluttertoast.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:appbridgenewplus/src/ui/novel_reader_page.dart';
import 'package:appbridgenewplus/appbridgenew_platform_interface.dart';
import 'package:appbridgenewplus/appbridgenew.dart';
import 'dart:async';

/*
 * 一个使用方法通道的 [AppbridgenewPlatform] 实现。
 */
class MethodChannelAppbridgenew extends AppbridgenewPlatform {
  // 用于与原生平台交互的方法通道。
  @visibleForTesting
  final methodChannel = const MethodChannel('com.example.appbridgenew/app');

  // 存储待处理的APK安装
  final Map<String, Completer<bool?>> _pendingApkInstalls = {};

  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  /*
   * [MethodChannelAppbridgenew] 的构造函数。
   */
  MethodChannelAppbridgenew() {
    _setupMethodCallHandler();
    _initializeNotifications();
  }

  /*
   * 初始化通知。
   */
  void _initializeNotifications() async {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/icon_h5sdk_new');
    const DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings();
    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );
    await _flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse:
          (NotificationResponse notificationResponse) async {
        final String? payload = notificationResponse.payload;
        Appbridgenew().emitEvent('notifications.click', {
          'id': notificationResponse.id.toString(),
          'actionId': notificationResponse.actionId,
          'input': notificationResponse.input,
          'payload': payload != null ? jsonDecode(payload) : null,
        });
      },
    );
  }

  @override
  Future<void> showLocalNotification(Map<String, dynamic> params) async {
    try {
      // 在 iOS 上显示通知前先请求权限
      if (io.Platform.isIOS) {
        await permissionRequest('notifications');
      }

      final id = params['id'] as String? ?? '0';
      final title = params['title'] as String? ?? '';
      final body = params['body'] as String? ?? '';
      final subtitle = params['subtitle'] as String?;
      final payload = params['payload'] as Map<String, dynamic>?;
      final at = params['at'] as int?;
      final sound = params['sound'] as bool?;
      final badge = params['badge'] as int?;
      final channelId = params['channelId'] as String?;

      final AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        channelId ?? 'appbridge_channel',
        'AppBridge Notifications',
        channelDescription: 'Notifications from AppBridge H5 SDK',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: false,
        sound: sound == true
            ? const RawResourceAndroidNotificationSound('notification')
            :
            null,
      );
      final DarwinNotificationDetails iOSPlatformChannelSpecifics =
          DarwinNotificationDetails(
        subtitle: subtitle,
        badgeNumber: badge,
        presentSound: sound,
      );
      final NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
        iOS: iOSPlatformChannelSpecifics,
      );

      if (at != null) {
        await _flutterLocalNotificationsPlugin.zonedSchedule(
          int.tryParse(id) ?? 0,
          title,
          body,
          tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, at),
          platformChannelSpecifics,
          payload: payload != null ? jsonEncode(payload) : null,
          androidAllowWhileIdle: true,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } else {
        await _flutterLocalNotificationsPlugin.show(
          int.tryParse(id) ?? 0,
          title,
          body,
          platformChannelSpecifics,
          payload: payload != null
              ? jsonEncode(payload)
              :
              null,
        );
      }
    } catch (e) {}
  }

  /*
   * 设置方法调用处理器。
   */
  void _setupMethodCallHandler() {
    methodChannel.setMethodCallHandler((MethodCall call) async {
      switch (call.method) {
        case 'onApkInstallResult':
          final status = call.arguments['status'] as String;
          final path = call.arguments['path'] as String?;
          final errorCode = call.arguments['errorCode'] as String?;
          final errorMessage = call.arguments['errorMessage'] as String?;

          if (path != null && _pendingApkInstalls.containsKey(path)) {
            final completer = _pendingApkInstalls.remove(path)!;
            if (status == 'success') {
              completer.complete(true);
            } else {
              completer.complete(false);
            }
          }
          break;
      }
      return null;
    });
  }

  @override
  Future<String?> getPlatformVersion() async {
    final version =
        await methodChannel.invokeMethod<String>('getPlatformVersion');
    return version;
  }

  @override
  Future<void> openSystemSettings(String? section) async {
    await methodChannel
        .invokeMethod<void>('openSystemSettings', {'section': section});
  }

  @override
  Future<Map<String, dynamic>> getEnv() async {
    final Map<String, dynamic>? env =
        await methodChannel.invokeMapMethod<String, dynamic>('getEnv');
    return env ?? {};
  }

  @override
  Future<bool> hasMethod(String path) async {
    final bool? result =
        await methodChannel.invokeMethod<bool>('hasMethod', {'path': path});
    return result ?? false;
  }

  @override
  Future<List<String>> getCapabilities() async {
    final List<String>? result =
        await methodChannel.invokeListMethod<String>('getCapabilities');
    return result ?? [];
  }

  @override
  Future<Map<String, dynamic>> ready() async {
    return {'code': 0, 'data': true};
  }

  @override
  Future<bool?> isVpnEnabled() async {
    try {
      return await methodChannel.invokeMethod<bool>('isVpnEnabled');
    } on PlatformException catch (e) {
      return false;
    }
  }

  @override
  Future<bool?> isNetworkRestricted() async {
    try {
      return await methodChannel.invokeMethod<bool>('isNetworkRestricted');
    } on PlatformException catch (e) {
      return false;
    }
  }

  @override
  Future<Map<String, dynamic>> getVersion() async {
    return await _getAppVersionInfo();
  }

  // 获取应用版本信息。
  Future<Map<String, dynamic>> _getAppVersionInfo() async {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();
    DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    String platform;
    String osVersion;
    String manufacturer;
    String model;
    String locale = io.Platform.localeName;
    String region = 'Unknown';
    int? sdkInt;

    if (io.Platform.isAndroid) {
      AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
      platform = 'Android';
      osVersion = androidInfo.version.release;
      manufacturer = androidInfo.manufacturer;
      model = androidInfo.model;
      sdkInt = androidInfo.version.sdkInt;
      region = locale.split('-').last;
    } else if (io.Platform.isIOS) {
      IosDeviceInfo iosInfo = await deviceInfo.iosInfo;
      platform = 'iOS';
      osVersion = iosInfo.systemVersion;
      manufacturer = 'Apple';
      model = iosInfo.utsname.machine;
      sdkInt = null;
      region = locale.split('-').last;
    } else {
      platform = 'Unknown';
      osVersion = 'Unknown';
      manufacturer = 'Unknown';
      model = 'Unknown';
      sdkInt = null;
    }

    return {
      'bridgeVersion': packageInfo.version,
      'appId': packageInfo.packageName,
      'appName': packageInfo.appName,
      'packageName': packageInfo.packageName,
      'appVersion': packageInfo.version,
      'buildNumber': packageInfo.buildNumber,
      'platform': platform,
      'systemType': platform,
      'osVersion': osVersion,
      'manufacturer': manufacturer,
      'deviceModel': model,
      'brand': manufacturer,
      'sdkInt': sdkInt,
      'channel': 'default',
      'region': region,
      'lang': locale.split('-').first,
      'isDebug': kDebugMode,
    };
  }

  @override
  Future<void> openVpnSettings() async {
    await methodChannel.invokeMethod<void>('openVpnSettings');
  }

  @override
  Future<bool?> addShortcuts(String title, String url) async {
    try {
      return await methodChannel
          .invokeMethod<bool>('addShortcuts', {'title': title, 'url': url});
    } on PlatformException catch (e) {
      Fluttertoast.showToast(
          msg: "添加快捷方式失败: ${e.message}", toastLength: Toast.LENGTH_LONG);
      return false;
    } catch (e) {
      Fluttertoast.showToast(
          msg: "添加快捷方式失败: 未知错误", toastLength: Toast.LENGTH_LONG);
      return false;
    }
  }

  @override
  Future<bool?> setAppIcon(String? styleId) async {
    return await methodChannel
        .invokeMethod<bool>('setAppIcon', {'styleId': styleId});
  }

  @override
  Future<void> exitApp() async {
    await methodChannel.invokeMethod<void>('exitApp');
  }

  @override
  Future<void> minimizeApp() async {
    await methodChannel.invokeMethod<void>('minimizeApp');
  }

  @override
  Future<void> setTitle(String title, {String? subtitle}) async {
    await methodChannel.invokeMethod<void>('setTitle', {
      'title': title,
      'subtitle': subtitle,
    });
  }

  @override
  Future<void> setBars({bool? hidden, String? color, String? style}) async {
    await methodChannel.invokeMethod<void>('setBars', {
      'hidden': hidden,
      'color': color,
      'style': style,
    });
  }

  @override
  Future<Map<String, dynamic>> open(
      {required String url,
      String? title,
      bool? animated,
      bool? modal,
      bool? inExternal}) async {
    final context = AppbridgenewPlatform.instance.navigatorKey.currentContext;
    if (context == null) {
      return {
        'code': -1,
        'data': false,
        'msg': 'BuildContext is null, could not navigate.'
      };
    }

    if (inExternal == true) {
      if (await canLaunchUrl(Uri.parse(url))) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        return {'code': 0, 'data': true, 'msg': 'Opened URL externally'};
      } else {
        return {
          'code': -1,
          'data': false,
          'msg': 'Could not launch $url externally.'
        };
      }
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) {
          return Scaffold(
            appBar: AppBar(
              title: Text(title ?? 'Page'),
            ),
            body: Center(
              child: Text(
                  'Opened internal URL: $url (Modal: $modal, Animated: ${animated ?? true})'),
            ),
          );
        },
        fullscreenDialog:
            modal ?? false,
      ),
    );

    return {'code': 0, 'data': true, 'msg': 'Opened internal URL'};
  }

  @override
  Future<void> close({int? steps}) async {
    final context = AppbridgenewPlatform.instance.navigatorKey.currentContext;
    if (context == null) {
      return;
    }

    if (steps == -1) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else if (steps != null && steps > 0) {
      int count = 0;
      Navigator.of(context).popUntil((route) {
        return count++ == steps || route.isFirst;
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Future<void> replace({required String url}) async {
    final context = AppbridgenewPlatform.instance.navigatorKey.currentContext;
    if (context == null) {
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) {
          return Scaffold(
            appBar: AppBar(
              title: Text('Replaced Page'),
            ),
            body: Center(
              child: Text('Replaced with URL: $url'),
            ),
          );
        },
      ),
    );
  }

  @override
  Future<void> toast(String text, {int? duration}) async {
    Fluttertoast.showToast(
      msg: text,
      toastLength: duration != null && duration > 2000
          ? Toast.LENGTH_LONG
          :
          Toast.LENGTH_SHORT,
      gravity: ToastGravity.BOTTOM,
      timeInSecForIosWeb: (duration ?? 2000) ~/ 1000,
      backgroundColor: Colors.black.withOpacity(0.7),
      textColor: Colors.white,
      fontSize: 16.0,
    );
  }

  @override
  Future<Map<String, dynamic>> setVpn(
      bool on, Map<String, dynamic>? config) async {
    final Map<String, dynamic>? result =
        await methodChannel.invokeMapMethod<String, dynamic>('setVpn', {
      'on': on,
      'config': config,
    });
    return result ??
        {'success': false, 'message': 'Unknown error from native setVpn'};
  }

  @override
  Future<void> alert(
      {String? title, required String message, String? okText}) async {
    await showDialog(
      context: AppbridgenewPlatform.instance.navigatorKey.currentContext!,
      builder: (BuildContext context) {
        return AlertDialog(
          title: title != null ? Text(title) : null,
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(okText ?? '确定'),
            ),
          ],
        );
      },
    );
  }

  @override
  Future<Map<String, dynamic>> confirm(
      {String? title,
      required String message,
      String? okText,
      String? cancelText}) async {
    bool? result = await showDialog<bool>(
      context: AppbridgenewPlatform.instance.navigatorKey.currentContext!,
      builder: (BuildContext context) {
        return AlertDialog(
          title: title != null ? Text(title) : null,
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(false);
              },
              child: Text(cancelText ?? '取消'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(true);
              },
              child: Text(okText ?? '确定'),
            ),
          ],
        );
      },
    );
    return {'ok': result ?? false};
  }

  @override
  Future<Map<String, dynamic>> actionSheet(
      {String? title, required List<Map<String, dynamic>> items}) async {
    final result = await showModalBottomSheet<String>(
      context: AppbridgenewPlatform.instance.navigatorKey.currentContext!,
      builder: (BuildContext context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (title != null)
                ListTile(
                  title: Text(title,
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ...items.map((item) {
                return ListTile(
                  leading: item['icon'] != null ? Icon(Icons.star) :
                  null,
                  title: Text(item['text'] as String),
                  onTap: () {
                    Navigator.of(context).pop(item['id'] as String);
                  },
                );
              }).toList(),
              ListTile(
                title: Text('取消'),
                onTap: () {
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
        );
      },
    );
    return {'id': result};
  }

  @override
  Future<Map<String, dynamic>> loading(
      {required bool visible, String? text}) async {

    if (visible) {
      final String loadingId =
          'mock_loading_${DateTime.now().millisecondsSinceEpoch}';
      final cancelJs = '''
        (function() {
          const loadingId = '$loadingId';
          return function() {
            if (window.AppBridge && window.AppBridge.ui && window.AppBridge.ui.loading) {
              window.AppBridge.ui.loading({visible: false, id: loadingId});
            }
          };
        })();
      ''';
      return {'id': loadingId, 'cancel': cancelJs};
    } else {
      return {'id': null, 'cancel': null};
    }
  }

  @override
  Future<Map<String, dynamic>> checkUpdate() async {
    const mockDownloadUrl = 'https://apk.loapk.com/51dongman_android/yjdm_01_2.28.apk';
    return {
      'hasUpdate': true,
      'version': '1.1.1',
      'releaseNotes':'Mock Release Notes: Fixed some bugs and improved performance.',
      'downloadUrl': mockDownloadUrl,
    };
  }

  @override
  Future<String?> applyUpdate(String? url, {String? downloadId}) async {
    if (io.Platform.isAndroid) {
      try {
        if (url != null && url.isNotEmpty) {
          final String finalDownloadId = downloadId ??
              'apk_update_${DateTime.now().millisecondsSinceEpoch}';
          final Map<String, dynamic> downloadResponse =
              await apkDownload(
            url: url,
            id: finalDownloadId,
            saveToDir: '/storage/emulated/0/Download',
          );
          if (downloadResponse['id'] != null) {
            return downloadResponse['id'] as String?;
          } else {
            return null;
          }
        } else {
          return null;
        }
      } catch (e) {
    
        return null;
      }
    } else {
      return null;
    }
  }

  @override
  Future<Map<String, dynamic>> getStatus() async {
    try {
      final Map<String, dynamic>? result =
          await methodChannel.invokeMapMethod<String, dynamic>('getStatus');
      return result ?? {};
    } on PlatformException catch (e) {
      return {
        'foreground': false,
        'powerSave': false,
        'vpnEnabled': false,
        'networkRestricted': false,
        'error': e.message,
      };
    }
  }

  @override
  Future<Map<String, dynamic>> safeArea() async {
    final BuildContext? context =
        AppbridgenewPlatform.instance.navigatorKey.currentContext;
    if (context != null) {
      final MediaQueryData mediaQuery = MediaQuery.of(context);
      return {
        'top': mediaQuery.padding.top,
        'bottom': mediaQuery.padding.bottom,
        'left': mediaQuery.padding.left,
        'right': mediaQuery.padding.right,
      };
    }
    return {
      'top': 0.0,
      'bottom': 0.0,
      'left': 0.0,
      'right': 0.0,
    };
  }

  @override
  Future<Map<String, dynamic>?> storageGet(String key) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final value = prefs.get(key);
    if (value != null) {
      return {'key': key, 'value': value};
    }
    return null;
  }

  @override
  Future<bool?> storageSet(String key, dynamic value, {int? ttlSec}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    bool result = false;
    if (value is bool) {
      result = await prefs.setBool(key, value);
    } else if (value is int) {
      result = await prefs.setInt(key, value);
    } else if (value is double) {
      result = await prefs.setDouble(key, value);
    } else if (value is String) {
      result = await prefs.setString(key, value);
    } else if (value is List<String>) {
      result = await prefs.setStringList(key, value);
    } else {
      result = await prefs.setString(key, value.toString());
    }

    if (ttlSec != null && ttlSec > 0 && result) {
      final expiryKey = '${key}_expiry';
      final expiryTime =
          DateTime.now().millisecondsSinceEpoch + (ttlSec * 1000);
      await prefs.setInt(expiryKey, expiryTime);
    }
    return result;
  }

  @override
  Future<bool?> storageRemove(String key) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final expiryKey = '${key}_expiry';
    await prefs.remove(expiryKey);
    return await prefs.remove(key);
  }

  @override
  Future<bool?> storageClear({String? scope}) async {
    return await clearCache(scope);
  }

  @override
  Future<bool> permissionCheck(String name) async {
    PermissionStatus status = await _getPermissionStatus(name);
    return status.isGranted;
  }

  @override
  Future<bool> permissionRequest(String name) async {
    PermissionStatus status = await _requestPermission(name);
    return status.isGranted;
  }

  @override
  Future<bool> permissionEnsure(String name, Function action) async {
    PermissionStatus status = await _getPermissionStatus(name);
    if (status.isGranted) {
      await action();
      return true;
    }
    else {
      status = await _requestPermission(name);
      if (status.isGranted) {
        await action();
        return true;
      }
    }
    return false;
  }

  // 获取权限状态。
  Future<PermissionStatus> _getPermissionStatus(String name) async {
    switch (name) {
      case 'camera':
        return await Permission.camera.status;
      case 'photo':
        return await Permission.photos.status;
      case 'mic':
        return await Permission.microphone.status;
      case 'location':
        return await Permission.locationWhenInUse.status;
      case 'bluetooth':
        return await Permission.bluetooth.status;
      case 'nfc':
        return await Permission.unknown.status;
      case 'notifications':
        return await Permission.notification.status;
      case 'storage':
        return await Permission.storage.status;
      case 'contacts':
        return await Permission.contacts.status;
      case 'sms':
        return await Permission.sms.status;
      case 'phone':
        return await Permission.phone.status;
      case 'biometric':
        return await Permission.sensors.status;
      default:
        return PermissionStatus.denied;
    }
  }

  // 请求权限。
  Future<PermissionStatus> _requestPermission(String name) async {
    switch (name) {
      case 'camera':
        return await Permission.camera.request();
      case 'photo':
        return await Permission.photos.request();
      case 'mic':
        return await Permission.microphone.request();
      case 'location':
        return await Permission.locationWhenInUse.request();
      case 'bluetooth':
        return await Permission.bluetooth.request();
      case 'nfc':
        return await Permission.unknown.request();
      case 'notifications':
        if (io.Platform.isIOS) {
          final bool? granted = await methodChannel
              .invokeMethod<bool>('permission.requestNotifications');
          return (granted == true)
              ? PermissionStatus.granted
              : PermissionStatus.denied;
        }
        return await Permission.notification.request();
      case 'storage':
        return await Permission.storage.request();
      case 'contacts':
        return await Permission.contacts.request();
      case 'sms':
        return await Permission.sms.request();
      case 'phone':
        return await Permission.phone.request();
      case 'biometric':
        return await Permission.sensors.request();
      default:
        return PermissionStatus.denied;
    }
  }

  @override
  Future<Map<String, dynamic>> getInfo() async {
    final response = await Appbridgenew().device?.handleMethod('getInfo', {});
    if (response != null &&
        response.code == 0 &&
        response.data is Map<String, dynamic>) {
      return response.data as Map<String, dynamic>;
    }
    throw PlatformException(
        code: (response?.code ?? -1).toString(),
        message: response?.msg ?? 'Failed to get device info');
  }

  @override
  Future<Map<String, dynamic>> getBattery() async {
    final Map<String, dynamic>? result =
        await methodChannel.invokeMapMethod<String, dynamic>('getBattery');
    return result ??
        {
          'level': 0.0,
          'charging': false,
          'powerSave': false
        };
  }

  @override
  Future<Map<String, dynamic>> getStorageInfo() async {
    final response =
        await Appbridgenew().device?.handleMethod('getStorageInfo', {});
    if (response != null &&
        response.code == 0 &&
        response.data is Map<String, dynamic>) {
      return response.data as Map<String, dynamic>;
    }
    throw PlatformException(
        code: (response?.code ?? -1).toString(),
        message: response?.msg ?? 'Failed to get storage info');
  }

  @override
  Future<Map<String, dynamic>> getMemoryInfo() async {
    final response =
        await Appbridgenew().device?.handleMethod('getMemoryInfo', {});
    if (response != null &&
        response.code == 0 &&
        response.data is Map<String, dynamic>) {
      return response.data as Map<String, dynamic>;
    }
    throw PlatformException(
        code: (response?.code ?? -1).toString(),
        message: response?.msg ?? 'Failed to get memory info');
  }

  @override
  Future<Map<String, dynamic>> getCpuInfo() async {
    final response =
        await Appbridgenew().device?.handleMethod('getCpuInfo', {});
    if (response != null &&
        response.code == 0 &&
        response.data is Map<String, dynamic>) {
      return response.data as Map<String, dynamic>;
    }
    throw PlatformException(
        code: (response?.code ?? -1).toString(),
        message: response?.msg ?? 'Failed to get CPU info');
  }

  @override
  Future<Map<String, dynamic>> getInstallationIds() async {
    final result = await methodChannel
        .invokeMapMethod<String, dynamic>('getInstallationIds');
    return result ?? {};
  }

  @override
  Future<bool?> isLowMemory() async {
    return await methodChannel.invokeMethod<bool>('isLowMemory');
  }

  @override
  Future<Map<String, dynamic>> getToken() async {
    final result =
        await methodChannel.invokeMapMethod<String, dynamic>('getToken');
    return result ?? {};
  }

  @override
  Future<Map<String, dynamic>> refreshToken() async {
    final result =
        await methodChannel.invokeMapMethod<String, dynamic>('refreshToken');
    return result ?? {};
  }

  @override
  Future<void> shareWithPlatforms(
      {String? text,
      String? url,
      String? image,
      List<String>? platforms}) async {
    String shareContent = text ?? '';
    if (url != null && url.isNotEmpty) {
      shareContent = shareContent.isEmpty
          ? url
          :
          shareContent + '\n' + url;
    }

    if (image != null && image.startsWith('http')) {
      shareContent = shareContent.isEmpty ? image : shareContent + '\n' + image;
      await Share.share(shareContent);
    } else if (image != null) {
      try {
        final file = io.File(image);
        if (await file.exists()) {
          await Share.shareXFiles([XFile(file.path)], text: shareContent);
        } else {
          await Share.share(shareContent);
        }
      } catch (e) {
        await Share.share(shareContent);
      }
    } else {
      await Share.share(shareContent);
    }
  }

  @override
  Future<void> shareCopyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
  }

  @override
  Future<String?> clipboardGet() async {
    final ClipboardData? clipboardData =
        await Clipboard.getData(Clipboard.kTextPlain);
    return clipboardData?.text;
  }

  @override
  Future<bool?> clipboardSet(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  }

  @override
  Future<Map<String, dynamic>> makePayment(String productId, String payType,
      Map<String, dynamic> paymentDetails) async {
    final result = await methodChannel.invokeMapMethod<String, dynamic>('pay', {
      'productId': productId,
      'payType': payType,
      'paymentDetails': paymentDetails,
    });
    return result ?? {};
  }

  @override
  Future<Map<String, dynamic>> downloadStart(
      {required String url,
      String? id,
      String? fileName,
      Map<String, String>? headers,
      String? saveTo}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? defaultDownloadDir =
        prefs.getString('appbridge_default_download_dir');
    final String? localPath = await _findLocalPath();

    String actualSavedDir;

    if (url.toLowerCase().endsWith('.apk')) {
      actualSavedDir = '/storage/emulated/0/Download';
    } else {
      actualSavedDir = saveTo ?? defaultDownloadDir ?? localPath ?? '/';
    }

    if (actualSavedDir == '/') {
  
    }

    final taskId = await FlutterDownloader.enqueue(
      url: url,
      headers: headers ?? {},
      savedDir: actualSavedDir,
      fileName: fileName,
      showNotification: true,
      openFileFromNotification: true,
    );
    return {
      'id': taskId,
      'path': actualSavedDir != null && fileName != null
          ? '$actualSavedDir/$fileName'
          :
          null
    };
  }

  @override
  Future<void> downloadPause(String id) async {
    await FlutterDownloader.pause(taskId: id);
  }

  @override
  Future<void> downloadResume(String id) async {
    final newTaskId = await FlutterDownloader.resume(taskId: id);
  }

  @override
  Future<void> downloadCancel(String id) async {
    await FlutterDownloader.cancel(taskId: id);
  }

  @override
  Future<Map<String, dynamic>> downloadStatus(String id) async {
    final tasks = await FlutterDownloader.loadTasksWithRawQuery(
        query: 'SELECT * FROM task WHERE task_id="$id"');
    if (tasks != null && tasks.isNotEmpty) {
      final task = tasks.first;
      final String? speed = await getDownloadSpeed(id);
      return {
        'id': task.taskId,
        'progress': task.progress,
        'status':
            task.status.toString().split('.').last,
        'speed': speed ?? '0KB/s',
        'path': task.savedDir + '/' + task.filename!,
      };
    }
    return {};
  }

  @override
  Future<String?> getDownloadSpeed(String id) async {
    return await methodChannel
        .invokeMethod<String>('getDownloadSpeed', {'id': id});
  }

  @override
  Future<List<Map<String, dynamic>>> downloadList() async {
    final tasks = await FlutterDownloader.loadTasks();
    return tasks
            ?.map((task) => {
                  'id': task.taskId,
                  'progress': task.progress,
                  'status': task.status.toString().split('.').last,
                  'path': task.savedDir + '/' + task.filename!,
                })
            .toList() ??
        [];
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8(
      {required String url,
      String? id,
      String? saveToDir,
      int? tsConcurrency,
      Map<String, String>? headers,
      int? duration,
      bool? checkThumbnailCache}) async {
    try {
      final Map<String, dynamic>? result =
          await methodChannel.invokeMapMethod<String, dynamic>('m3u8Download', {
        'url': url,
        'id': id,
        'saveToDir': saveToDir,
        'tsConcurrency': tsConcurrency,
        'headers': headers,
        'duration': duration,
        'checkThumbnailCache': checkThumbnailCache,
      });
      return result ??
          {
            "id": id ?? "unknown-id",
            "status": "failed",
            "progress": 0,
            "error": "Native M3U8 download method returned null or empty."
          };
    } on PlatformException catch (e) {
      return {
        "id": id ?? "unknown-id",
        "status": "failed",
        "progress": 0,
        "error":
            "Native M3U8 download failed: ${e.message ?? 'Unknown PlatformException'}"
      };
    } catch (e) {
      return {
        "id": id ?? "unknown-id",
        "status": "failed",
        "progress": 0,
        "error": "Native M3U8 download failed: $e"
      };
    }
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8Pause(String id) async {
    final Map<String, dynamic>? result = await methodChannel
        .invokeMapMethod<String, dynamic>('m3u8Pause', {'id': id});
    return result ??
        {
          "id": id,
          "status": "failed",
          "error": "Native M3U8 pause method returned null or empty."
        };
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8Resume(String id) async {
    final Map<String, dynamic>? result = await methodChannel
        .invokeMapMethod<String, dynamic>('m3u8Resume', {'id': id});
    return result ??
        {
          "id": id,
          "status": "failed",
          "error": "Native M3U8 resume method returned null or empty."
        };
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8Cancel(String id) async {
    final Map<String, dynamic>? result = await methodChannel
        .invokeMapMethod<String, dynamic>('m3u8Cancel', {'id': id});
    return result ??
        {
          "id": id,
          "status": "failed",
          "error": "Native M3U8 cancel method returned null or empty."
        };
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8Status(String id) async {
    final Map<String, dynamic>? result = await methodChannel
        .invokeMapMethod<String, dynamic>('m3u8Status', {'id': id});
    return result ??
        {
          "id": id,
          "status": "failed",
          "error": "Native M3U8 status method returned null or empty."
        };
  }

  @override
  Future<Map<String, dynamic>> downloadM3u8ToMp4(
      {required String url,
      String? id,
      String? saveToDir,
      Map<String, String>? headers}) async {
    final Map<String, dynamic>? result = await methodChannel
        .invokeMapMethod<String, dynamic>('m3u8ToMp4',
            {'url': url, 'id': id, 'saveToDir': saveToDir, 'headers': headers});
    return result ??
        {
          "id": id,
          "status": "failed",
          "error":
              "Native M3U8 to MP4 conversion method returned null or empty."
        };
  }

  @override
  Future<Map<String, dynamic>> checkM3u8CacheStatus(
      {required String url}) async {
    try {
      final Map<String, dynamic>? result = await methodChannel
          .invokeMapMethod<String, dynamic>('checkM3u8CacheStatus', {
        'url': url,
      });
      return result ?? {"isCached": false, "localPath": null};
    } on PlatformException catch (e) {
      return {
        "isCached": false,
        "localPath": null,
        "error":
            "Native checkM3u8CacheStatus failed: ${e.message ?? 'Unknown PlatformException'}"
      };
    } catch (e) {
      return {
        "isCached": false,
        "localPath": null,
        "error": "Native checkM3u8CacheStatus failed: $e"
      };
    }
  }

  @override
  Future<String?> downloadGetDefaultDir() async {
    return await _findLocalPath();
  }

  @override
  Future<bool?> downloadSetDefaultDir(String path) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return await prefs.setString('appbridge_default_download_dir', path);
  }

  @override
  Future<String?> downloadGetFilePath(String id) async {
    final tasks = await FlutterDownloader.loadTasksWithRawQuery(
        query: 'SELECT * FROM task WHERE task_id="$id"');
    if (tasks != null && tasks.isNotEmpty) {
      final task = tasks.first;
      return task.savedDir + '/' + task.filename!;
    }
    return null;
  }

  // 查找本地路径。
  Future<String?> _findLocalPath() async {
    if (io.Platform.isAndroid) {
      return (await getExternalStorageDirectory())?.path;
    } else if (io.Platform.isIOS) {
      return (await getApplicationDocumentsDirectory())?.path;
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>> apkDownload(
      {required String url,
      String? id,
      String? saveToDir,
      Map<String, String>? headers}) async {
    final result =
        await methodChannel.invokeMapMethod<String, dynamic>('apkDownload', {
      'url': url,
      'id': id,
      'saveToDir': saveToDir,
      'headers': headers,
    });
    return result ?? {};
  }

  @override
  Future<bool?> apkInstall(String path) async {
    String cleanedPath = path;
    if (cleanedPath.startsWith('file://')) {
      cleanedPath = Uri.parse(cleanedPath).toFilePath();
    }

    final completer = Completer<bool?>();
    _pendingApkInstalls[cleanedPath] = completer; 

    try {
      final bool? nativeResult =
          await methodChannel.invokeMethod<bool>('apkInstall', {'path': cleanedPath});
      if (nativeResult == false) {
        if (!completer.isCompleted) {
          completer.complete(false);
        }
      } else if (nativeResult == true) {
        if (!completer.isCompleted) {
          completer.complete(true);
        }
      }
    } catch (e) {
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    }
    return completer.future;
  }

  @override
  Future<bool?> apkOpen(String packageName,
      {String? scheme, Map<String, dynamic>? params}) async {
    return await methodChannel.invokeMethod<bool>('apkOpen', {
      'packageName': packageName,
      'scheme': scheme,
      'params': params,
    });
  }

  @override
  Future<bool?> apkIsInstalled(String packageName) async {
    return await methodChannel
        .invokeMethod<bool>('apkIsInstalled', {'packageName': packageName});
  }

  @override
  Future<Map<String, dynamic>> cacheGetSize() async {
    String? cacheDirPath;
    if (io.Platform.isAndroid) {
      cacheDirPath = (await getTemporaryDirectory())?.path;
    } else if (io.Platform.isIOS) {
      cacheDirPath =
          (await getTemporaryDirectory())?.path;
    }

    if (cacheDirPath == null) {
      return {'size': 0, 'unit': 'bytes'};
    }

    final cacheDir = io.Directory(cacheDirPath);
    int totalSize = 0;
    if (cacheDir.existsSync()) {
      final files = cacheDir.listSync(recursive: true, followLinks: false);
      for (final file in files) {
        if (file is io.File) {
          totalSize += (await file.length()).toInt();
        }
      }
    }
    return {'size': totalSize, 'unit': 'bytes'};
  }

  @override
  Future<int?> getWebViewCacheSize() async {
    return await methodChannel.invokeMethod<int>('getWebViewCacheSize');
  }

  @override
  Future<int?> getImageCacheSize() async {
    return await methodChannel.invokeMethod<int>('getImageCacheSize');
  }

  @override
  Future<bool?> clearWebViewData() async {
    return await methodChannel.invokeMethod<bool>('clearWebViewData');
  }

  @override
  Future<bool?> clearImageCache() async {
    return await methodChannel.invokeMethod<bool>('clearImageCache');
  }

  @override
  Future<bool?> clearCache(String? type) async {
    return await methodChannel.invokeMethod<bool>('clearCache', {'type': type});
  }

  @override
  Future<bool?> openDeepLink(String url) async {
    return await methodChannel.invokeMethod<bool>('openDeepLink', {'url': url});
  }

  @override
  Future<Map<String, dynamic>?> parseDeepLink({String? url}) async {
    return await methodChannel
        .invokeMapMethod<String, dynamic>('parseDeepLink', {'url': url});
  }

  @override
  Future<Map<String, dynamic>> startLiveActivity(
      Map<String, dynamic> params) async {
    final result = await methodChannel.invokeMapMethod<String, dynamic>(
        'startLiveActivity', params);
    return result ?? {};
  }

  @override
  Future<Map<String, dynamic>> updateLiveActivity(
      Map<String, dynamic> params) async {
    final result = await methodChannel.invokeMapMethod<String, dynamic>(
        'updateLiveActivity', params);
    return result ?? {};
  }

  @override
  Future<Map<String, dynamic>> stopLiveActivity(
      Map<String, dynamic> params) async {
    final result = await methodChannel.invokeMapMethod<String, dynamic>(
        'stopLiveActivity', params);
    return result ?? {};
  }

  @override
  Future<bool?> openContent(String module, String id, String url,
      {String? title}) async {
    return await methodChannel.invokeMethod<bool>('${module}.open', {
      'id': id,
      'url': url,
      'title': title,
    });
  }

  @override
  Future<Map<String, dynamic>> initLiveStream(String id, String url,
      {String? config}) async {
    final result =
        await methodChannel.invokeMapMethod<String, dynamic>('initLiveStream', {
      'id': id,
      'url': url,
      'config': config,
    });
    return result ?? {};
  }

  @override
  Future<bool?> startLiveStream(String id) async {
    return await methodChannel
        .invokeMethod<bool>('startLiveStream', {'id': id});
  }

  @override
  Future<bool?> stopLiveStream(String id) async {
    return await methodChannel.invokeMethod<bool>('stopLiveStream', {'id': id});
  }

  @override
  Future<bool?> playLiveStream(String id) async {
    return await methodChannel.invokeMethod<bool>('playLiveStream', {'id': id});
  }

  @override
  Future<bool?> pauseLiveStream(String id) async {
    return await methodChannel
        .invokeMethod<bool>('pauseLiveStream', {'id': id});
  }

  @override
  Future<bool?> muteLiveStream(String id, bool muted) async {
    return await methodChannel
        .invokeMethod<bool>('muteLiveStream', {'id': id, 'muted': muted});
  }

  @override
  Future<bool?> sendChatMessage(String id, String message) async {
    return await methodChannel
        .invokeMethod<bool>('sendChatMessage', {'id': id, 'message': message});
  }

  @override
  Future<bool?> sendGift(String id, String giftId, int count) async {
    return await methodChannel.invokeMethod<bool>(
        'sendGift', {'id': id, 'giftId': giftId, 'count': count});
  }

  @override
  Future<void> haptics(String style) async {
    switch (style) {
      case 'light':
        await HapticFeedback.lightImpact();
        break;
      case 'medium':
        await HapticFeedback.mediumImpact();
        break;
      case 'heavy':
        await HapticFeedback.heavyImpact();
        break;
      default:
        break;
    }
  }

  @override
  Future<void> shareOpen(
      {String? text,
      String? url,
      String? image,
      List<String>? platforms}) async {
    String shareContent = text ?? '';
    if (url != null && url.isNotEmpty) {
      shareContent = shareContent.isEmpty ? url : '$shareContent\n$url';
    }

    if (image != null && image.startsWith('http')) {
      shareContent = shareContent.isEmpty ? image : '$shareContent\n$image';
      await Share.share(shareContent);
    } else if (image != null) {
      try {
        final file = io.File(image);
        if (await file.exists()) {
          await Share.shareXFiles([XFile(file.path)], text: shareContent);
        } else {
          await Share.share(shareContent);
        }
      } catch (e) {
        await Share.share(shareContent);
      }
    } else {
      await Share.share(shareContent);
    }
  }

  @override
  Future<bool?> addBookmark(String id, Map<String, dynamic> bookmark) async {
    Appbridgenew()
        .emitEvent('book.bookmark.add', {'id': id, 'bookmark': bookmark});
    return true;
  }

  @override
  Future<bool?> removeBookmark(String id, String bookmarkId) async {
    Appbridgenew().emitEvent(
        'book.bookmark.remove', {'id': id, 'bookmarkId': bookmarkId});
    return true;
  }

  @override
  Future<bool?> addComicBookmark(
      String id, Map<String, dynamic> bookmark) async {
    Appbridgenew()
        .emitEvent('comics.bookmark.add', {'id': id, 'bookmark': bookmark});
    return true;
  }

  @override
  Future<Map<String, dynamic>> initComicReader(String id, String url,
      {String? title}) async {
    final result =
        await methodChannel.invokeMapMethod<String, dynamic>('comics.open', {
      'id': id,
      'url': url,
      'title': title,
    });
    return result ??
        {
          'id': id,
          'status': 'failed',
          'message': 'Native comics.open returned null'
        };
  }

  @override
  Future<Map<String, dynamic>> initNovelReader(String id, String url,
      {String? title}) async {
    final context = AppbridgenewPlatform.instance.navigatorKey.currentContext;
    if (context != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => NovelReaderPage(
            novelId: id,
            novelUrl: url,
            novelTitle: title,
            appBridge: Appbridgenew(),
          ),
        ),
      );
      return {
        'id': id,
        'status': 'success',
        'message': 'NovelReaderPage opened successfully'
      };
    } else {
      return {
        'id': id,
        'status': 'failed',
        'message': 'BuildContext is null, could not navigate.'
      };
    }
  }

  @override
  Future<Map<String, dynamic>> initVideoPlayer(String id, String url,
      {String? title}) async {
    final context = AppbridgenewPlatform.instance.navigatorKey.currentContext;
    if (context != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => VideoPlayerPage(
            videoId: id,
            videoUrl: url,
            title: title,
            appBridge: Appbridgenew(),
          ),
        ),
      );
      return {
        'id': id,
        'status': 'success',
        'message': 'VideoPlayerPage opened successfully'
      };
    } else {
      return {
        'id': id,
        'status': 'failed',
        'message': 'BuildContext is null, could not navigate.'
      };
    }
  }

  @override
  Future<bool?> playVideo(String id) async {
    return await methodChannel.invokeMethod<bool?>('playVideo', {'id': id});
  }

  @override
  Future<bool?> pauseVideo(String id) async {
    return await methodChannel.invokeMethod<bool?>('pauseVideo', {'id': id});
  }

  @override
  Future<bool?> seekVideo(String id, int positionMs) async {
    return await methodChannel
        .invokeMethod<bool?>('seekVideo', {'id': id, 'positionMs': positionMs});
  }

  @override
  Future<bool?> stopVideo(String id) async {
    return await methodChannel.invokeMethod<bool?>('stopVideo', {'id': id});
  }

  @override
  Future<bool?> setVolume(String id, double volume) async {
    return await methodChannel
        .invokeMethod<bool?>('setVolume', {'id': id, 'volume': volume});
  }

  @override
  Future<bool?> setPlaybackRate(String id, double rate) async {
    return await methodChannel
        .invokeMethod<bool?>('setPlaybackRate', {'id': id, 'rate': rate});
  }

  @override
  Future<List<VideoTrack>> getVideoTracks(String playerId) async {
    final List<Map<String, dynamic>>? result = await methodChannel
        .invokeListMethod<Map<String, dynamic>>(
            'getVideoTracks', {'playerId': playerId});
    return result?.map((trackMap) => VideoTrack.fromJson(trackMap)).toList() ??
        [];
  }

  @override
  Future<void> setSelectedVideoTrack(String playerId, VideoTrack track) async {
    await methodChannel.invokeMethod<void>('setSelectedVideoTrack',
        {'playerId': playerId, 'track': track.toJson()});
  }

  @override
  Future<bool?> enterPipMode(String videoId) async {
    return await methodChannel
        .invokeMethod<bool?>('enterPipMode', {'videoId': videoId});
  }

  @override
  Future<bool?> exitPipMode(String videoId) async {
    return await methodChannel
        .invokeMethod<bool?>('exitPipMode', {'videoId': videoId});
  }

  @override
  Future<void> notifyNovelReaderDismissed() async {
    Appbridgenew().notifyNovelReaderDismissed();
  }

  @override
  Future<Map<String, dynamic>> startReading(String text) async {
    final result = await methodChannel
        .invokeMapMethod<String, dynamic>('novel.startReading', {'text': text});
    return result ?? {'success': false, 'message': 'Failed to start reading'};
  }

  @override
  Future<void> appstoreOpen({required String appId}) async {
    final url = Uri.parse('https://apps.apple.com/app/id$appId');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
    }
  }

  @override
  Future<void> appstoreSearch({required String keyword}) async {
    final url = Uri.parse('https://apps.apple.com/search?term=$keyword');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
    }
  }

  @override
  Future<void> testflightOpen({required String inviteUrl}) async {
    final url = Uri.parse(inviteUrl);
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
    }
  }
}