/// 该文件定义了 AppBridge 的设备模块 [DeviceModule]。
/// 此模块提供了 H5 页面与原生应用交互的设备相关功能，
/// 允许 H5 获取设备的唯一标识、详细的设备信息（如型号、系统版本、屏幕参数）、
/// 电池状态、存储使用情况、内存信息和 CPU 信息等。
library;
import 'package:appbridgenewplus/appbridgenew_platform_interface.dart';
import 'base_module.dart';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../models/bridge_response.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import '../../appbridgenew.dart';
import 'dart:io';
import 'package:battery_plus/battery_plus.dart';
import '../models/device_info.dart';

/*
 * 设备模块实现
 */
class DeviceModule extends BaseModule {
  // 平台通道
  final MethodChannel _platform;

  /*
   * DeviceModule 构造函数
   */
  DeviceModule(this._platform);

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'getIds':
        return await _getIds();
      case 'getInfo':
        return await _getInfo();
      case 'getBattery':
        return await _getBattery();
      case 'getStorageInfo':
        return await _getStorageInfo();
      case 'getMemoryInfo':
        return await _getMemoryInfo();
      case 'getCpuInfo':
        return await _getCpuInfo();
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'device.getIds',
      'device.getInfo',
      'device.getBattery',
      'device.getStorageInfo',
      'device.getMemoryInfo',
      'device.getCpuInfo',
    ];
  }

  /*
   * 获取设备 ID
   */
  Future<BridgeResponse> _getIds() async {
    try {
      final Map<String, dynamic> ids = await AppbridgenewPlatform.instance.getInstallationIds();
      return BridgeResponse.success(ids);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取设备信息
   */
  Future<BridgeResponse> _getInfo() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final deviceInfo = DeviceInfoPlugin();
      final context = Appbridgenew().mainContext;
      if (context == null) {
        return BridgeResponse.error(-1, '没有可用的 BuildContext。');
      }
      final mediaQuery = MediaQuery.of(context);

      String platform = 'Unknown';
      String systemType = 'Unknown';
      String osVersion = 'Unknown';
      String manufacturer = 'Unknown';
      String brand = 'Unknown';
      String model = 'Unknown';
      int? sdkInt;

      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        platform = 'Android';
        systemType = 'Android';
        osVersion = 'Android ${androidInfo.version.release}';
        manufacturer = androidInfo.manufacturer;
        brand = androidInfo.brand;
        model = androidInfo.model;
        sdkInt = androidInfo.version.sdkInt;
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        platform = 'iOS';
        systemType = 'iOS';
        osVersion = 'iOS ${iosInfo.systemVersion}';
        manufacturer = 'Apple';
        brand = 'Apple';
        model = iosInfo.model;
      }

      final deviceInfoModel = DeviceInfo(
        platform: platform,
        systemType: systemType,
        osVersion: osVersion,
        manufacturer: manufacturer,
        brand: brand,
        model: model,
        appId: packageInfo.packageName,
        packageName: packageInfo.packageName,
        appVersion: packageInfo.version,
        buildNumber: packageInfo.buildNumber,
        sdkInt: sdkInt,
        screenWidth: mediaQuery.size.width.round(),
        screenHeight: mediaQuery.size.height.round(),
        pixelRatio: mediaQuery.devicePixelRatio,
        dpi: (mediaQuery.devicePixelRatio * 160).round(),
        physicalWidth: (mediaQuery.size.width * mediaQuery.devicePixelRatio).round(),
        physicalHeight: (mediaQuery.size.height * mediaQuery.devicePixelRatio).round(),
        locale: Platform.localeName.split('_').first,
        region: Platform.localeName.split('_').last,
        timezone: DateTime.now().timeZoneName,
      );

      return BridgeResponse.success(deviceInfoModel.toJson());
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取电池信息
   */
  Future<BridgeResponse> _getBattery() async {
    try {
      final battery = Battery();
      final batteryLevel = await battery.batteryLevel;
      final batteryState = await battery.batteryState;
      final isInBatterySaveMode = await battery.isInBatterySaveMode;

      final batteryInfo = {
        'level': batteryLevel / 100.0,
        'charging': batteryState == BatteryState.charging,
        'powerSave': isInBatterySaveMode,
      };

      return BridgeResponse.success(batteryInfo);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取存储信息
   */
  Future<BridgeResponse> _getStorageInfo() async {
    try {
      final Map<dynamic, dynamic> result =
          await _platform.invokeMethod('getStorageInfo');
      final totalStorage = result['total'] as int? ?? 0;
      final freeStorage = result['free'] as int? ?? 0;
      final unit = result['unit'] as String? ?? 'MB';

      final storageInfo = {
        'total': totalStorage,
        'free': freeStorage,
        'unit': unit,
      };

      return BridgeResponse.success(storageInfo);
    } on PlatformException catch (e) {
      return BridgeResponse.error(
          -1, "获取存储信息失败: '${e.message}'.");
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取内存信息
   */
  Future<BridgeResponse> _getMemoryInfo() async {
    try {
      final Map<dynamic, dynamic> result =
          await _platform.invokeMethod('getMemoryInfo');
      final totalMemory = result['total'] as int? ?? 0;
      final freeMemory = result['free'] as int? ?? 0;
      final lowMemoryStatus = result['lowMemory'] as bool? ?? false;
      final unit = result['unit'] as String? ?? 'MB';

      final memoryInfo = {
        'total': totalMemory,
        'free': freeMemory,
        'lowMemory': lowMemoryStatus,
        'unit': unit,
      };

      return BridgeResponse.success(memoryInfo);
    } on PlatformException catch (e) {
      return BridgeResponse.error(
          -1, "获取内存信息失败: '${e.message}'.");
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取 CPU 信息
   */
  Future<BridgeResponse> _getCpuInfo() async {
    try {
      final Map<dynamic, dynamic> result =
          await _platform.invokeMethod('getCpuInfo');
      final cores = (result['cores'] as int?) ?? 0;
      final arch = (result['arch'] as String?) ?? 'Unknown';
      final frequency = (result['frequency'] as String?) ?? 'Unknown';

      final cpuInfo = {
        'cores': cores,
        'arch': arch,
        'frequency': frequency,
      };

      return BridgeResponse.success(cpuInfo);
    } on PlatformException catch (e) {
      return BridgeResponse.error(
          -1, "获取 CPU 信息失败: '${e.message}'.");
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

}