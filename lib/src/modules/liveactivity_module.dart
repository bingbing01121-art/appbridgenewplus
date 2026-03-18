/// 该文件定义了 AppBridge 的实时活动模块 [LiveActivityModule]。
/// 此模块提供了 H5 页面与 iOS 原生 Live Activity 交互的功能，
/// 包括开始、更新和停止实时活动。
/// 由于 Live Activity 是 iOS 平台特有的功能 (iOS 16.1+)，
/// 该模块在非 iOS 平台上会返回错误。
library;

import 'package:flutter/material.dart';
import '../models/bridge_response.dart';
import 'base_module.dart';
import 'dart:io';
import 'ui_module.dart';
import '../../appbridgenewplus_platform_interface.dart';

/*
 * 实时活动模块
 */
class LiveActivityModule extends BaseModule {
  // UI 模块实例
  UIModule? _uiModule;

  /*
   * LiveActivityModule 构造函数
   */
  LiveActivityModule(this._uiModule);

  @override
  List<String> getAvailableActions() {
    return [
      'liveActivity.start',
      'liveActivity.update',
      'liveActivity.stop',
    ];
  }

  /*
   * 更新 UI 模块
   */
  void updateUIModule(UIModule uiModule) {
    _uiModule = uiModule;
  }

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    if (!Platform.isIOS) {
      final errorMessage =
          '实时活动是 iOS 特有的功能 (iOS 16.1+)。在 ${Platform.operatingSystem} 上不受支持。';
      _uiModule?.toast(message: errorMessage);
      return BridgeResponse.error(-1, errorMessage);
    }

    try {
      switch (action) {
        case 'start':
          final result =
              await AppbridgenewPlatform.instance.startLiveActivity(params);
          return BridgeResponse.success(result);
        case 'update':
          final result =
              await AppbridgenewPlatform.instance.updateLiveActivity(params);
          return BridgeResponse.success(result);
        case 'stop':
          final result =
              await AppbridgenewPlatform.instance.stopLiveActivity(params);
          return BridgeResponse.success(result);
        default:
          return BridgeResponse.error(-1, '实时活动的未知操作: $action');
      }
    } catch (e) {
      _uiModule?.toast(message: '实时活动出错: $e');
      return BridgeResponse.error(-1, '实时活动出错: $e');
    }
  }
}
