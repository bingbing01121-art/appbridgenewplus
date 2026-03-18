/// 该文件定义了 AppBridge 的核心模块 [CoreModule]。
/// 此模块提供与应用程序和设备环境相关的基础功能，
/// 例如获取应用程序版本信息、运行环境信息、检查特定方法是否存在 (has)、
/// 获取所有可用功能列表 (getCapabilities)、VPN 设置，
/// 以及处理桌面快捷方式和应用图标切换。
/// 它也负责监听应用的生命周期状态。
library;

import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:battery_plus/battery_plus.dart';
import '../../appbridgenewplus_platform_interface.dart';
import '../models/bridge_response.dart';
import '../models/environment_info.dart';
import '../models/version_info.dart';
import 'base_module.dart';

// 添加快捷方式回调
typedef OnAddShortcutCallback = Future<BridgeResponse> Function(
    String title, String url);
// 设置应用图标回调
typedef OnAppIconCallback = Future<BridgeResponse> Function(String styleId);

/*
 * Core模块实现
 */
class CoreModule extends BaseModule with WidgetsBindingObserver {
  // 平台通道
  final MethodChannel _platform;
  // 所有模块
  final List<BaseModule> _allModules;

  // 添加快捷方式回调
  OnAddShortcutCallback? _onAddShortcut;
  // 设置应用图标回调
  OnAppIconCallback? _onAppIcon;
  // 是否在前台
  bool _isForeground = true;
  // 是否已释放
  bool _isDisposed = false;

  /*
   * CoreModule 构造函数
   */
  CoreModule(this._platform, this._allModules) {
    WidgetsBinding.instance.addObserver(this);
  }

  /*
   * 释放资源
   */
  void dispose() {
    if (!_isDisposed) {
      WidgetsBinding.instance.removeObserver(this);
      _isDisposed = true;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
  }

  /*
   * 更新回调
   */
  void updateCallbacks({
    OnAddShortcutCallback? onAddShortcut,
    OnAppIconCallback? onAppIcon,
  }) {
    _onAddShortcut = onAddShortcut;
    _onAppIcon = onAppIcon;
  }

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'getVersion':
        return await _getVersion();
      case 'getEnv':
        return await _getEnv();
      case 'ready':
        return await _ready();
      case 'has':
        return await _has(params['path'] as String? ?? '');
      case 'getCapabilities':
        return await _getCapabilities();
      case 'setVpn':
        return await _setVpn(params);
      case 'addShortcuts':
        final title = params['title'] as String? ?? '';
        final url = params['url'] as String? ?? '';
        if (_onAddShortcut != null) {
          return await _onAddShortcut!(title, url);
        }
        return BridgeResponse.error(-1, '应用未提供 onAddShortcut 处理器');
      case 'appIcon':
        final styleId = params['styleId'] as String? ?? '';
        if (_onAppIcon != null) {
          return await _onAppIcon!(styleId);
        }
        return BridgeResponse.error(-1, '应用未提供 onAppIcon 处理器');
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    final List<String> allActions = [];
    for (final module in _allModules) {
      allActions.addAll(module.getAvailableActions());
    }
    return allActions.toSet().toList();
  }

  /*
   * 获取是否为模拟器
   */
  Future<bool> _getIsEmulator() async {
    final deviceInfoPlugin = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final androidInfo = await deviceInfoPlugin.androidInfo;
      return !androidInfo.isPhysicalDevice;
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfoPlugin.iosInfo;
      return !iosInfo.isPhysicalDevice;
    }
    return false;
  }

  /*
   * 获取版本信息
   */
  Future<BridgeResponse> _getVersion() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();

      final sdkPackageJsonString = await rootBundle.loadString(
        'packages/appbridgenewplus/assets/sdk_package.json',
      );
      final sdkPackageJson = json.decode(sdkPackageJsonString);
      final sdkVersion = sdkPackageJson['version'] as String? ?? '0.0.0';

      final deviceInfo = DeviceInfoPlugin();

      String platform = 'Unknown';
      String systemType = 'Unknown';
      String osVersion = 'Unknown';
      String manufacturer = 'Unknown';
      String deviceModel = 'Unknown';
      String brand = 'Unknown';
      int? sdkInt;

      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        platform = 'Android';
        systemType = 'Android';
        osVersion = 'Android ${androidInfo.version.release}';
        manufacturer = androidInfo.manufacturer;
        deviceModel = androidInfo.model;
        brand = androidInfo.brand;
        sdkInt = androidInfo.version.sdkInt;
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        platform = 'iOS';
        systemType = 'iOS';
        osVersion = 'iOS ${iosInfo.systemVersion}';
        manufacturer = 'Apple';
        deviceModel = iosInfo.model;
        brand = 'Apple';
      }

      final versionInfo = VersionInfo(
        bridgeVersion: sdkVersion,
        appId: packageInfo.packageName,
        appName: packageInfo.appName,
        packageName: packageInfo.packageName,
        appVersion: packageInfo.version,
        buildNumber: packageInfo.buildNumber,
        platform: platform,
        systemType: systemType,
        osVersion: osVersion,
        manufacturer: manufacturer,
        deviceModel: deviceModel,
        brand: brand,
        sdkInt: sdkInt,
        channel: 'AppStore',
        region: Platform.localeName.split('_').last,
        lang: Platform.localeName.split('_').first,
        isDebug: false,
      );

      return BridgeResponse.success(versionInfo.toJson());
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取环境信息
   */
  Future<BridgeResponse> _getEnv() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final connectivity = Connectivity();
      final ConnectivityResult connectivityResult =
          await connectivity.checkConnectivity();

      String networkType = 'none';
      switch (connectivityResult) {
        case ConnectivityResult.wifi:
          networkType = 'wifi';
          break;
        case ConnectivityResult.ethernet:
          networkType = 'wifi';
          break;
        case ConnectivityResult.mobile:
          networkType = '4g';
          break;
        case ConnectivityResult.bluetooth:
          networkType = 'bluetooth';
          break;
        case ConnectivityResult.vpn:
          networkType = 'vpn';
          break;
        case ConnectivityResult.other:
          networkType = 'other';
          break;
        case ConnectivityResult.none:
          networkType = 'none';
          break;
      }

      final envInfo = EnvironmentInfo(
        env: 'prod',
        channel: 'AppStore',
        region: Platform.localeName.split('_').last,
        lang: Platform.localeName.split('_').first,
        timezone: DateTime.now().timeZoneName,
        networkType: networkType,
        isDebug: kDebugMode,
        isEmulator: await _getIsEmulator(),
        buildType:
            kReleaseMode ? 'release' : (kDebugMode ? 'debug' : 'profile'),
        commitHash: null,
        featureFlags: [],
        appId: packageInfo.packageName,
        foreground: _isForeground,
        powerSave: await Battery().isInBatterySaveMode,
        vpnEnabled: await AppbridgenewPlatform.instance.isVpnEnabled() ?? false,
        networkRestricted:
            await AppbridgenewPlatform.instance.isNetworkRestricted() ?? false,
      );

      return BridgeResponse.success(envInfo.toJson());
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 准备就绪
   */
  Future<BridgeResponse> _ready() async {
    return BridgeResponse.success(true);
  }

  /*
   * 检测方法是否存在
   */
  Future<BridgeResponse> _has(String path) async {
    return BridgeResponse.success(getAvailableActions().contains(path));
  }

  /*
   * 获取可用方法列表
   */
  Future<BridgeResponse> _getCapabilities() async {
    return BridgeResponse.success(getAvailableActions());
  }

  /*
   * 设置VPN
   */
  Future<BridgeResponse> _setVpn(Map<String, dynamic> params) async {
    try {
      final bool on = params['on'] as bool? ?? false;
      final Map<String, dynamic>? config =
          params['config'] as Map<String, dynamic>?;

      if (on && config == null) {
        return BridgeResponse.error(
          -1,
          '打开 VPN 时需要 VPN 配置',
        );
      }

      final result = await _platform.invokeMethod('setVpn', {
        'on': on,
        'config': config,
      });
      return BridgeResponse.success(result);
    } on PlatformException catch (e) {
      int errorCode;
      try {
        errorCode = int.parse(e.code);
      } catch (_) {
        errorCode = -1;
      }
      return BridgeResponse.error(
        errorCode,
        e.message ?? '未知平台异常',
      );
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }
}
