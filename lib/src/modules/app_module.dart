/// 该文件定义了 AppBridge 的应用模块 [AppModule]。
/// 此模块提供了 H5 页面与原生应用交互的应用管理功能，
/// 例如获取应用状态、打开系统设置、退出应用、最小化应用，
/// 以及进行应用更新检查和应用更新操作。
import 'dart:async';
import 'dart:io' as io;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';
import '../../appbridgenew_platform_interface.dart';
import '../../appbridgenew.dart';

/*
 * 应用模块
 */
class AppModule extends BaseModule {
  // 平台通道
  final MethodChannel _platform;
  // AppBridgeNew 实例
  final Appbridgenew _appbridgenew;

  // 应用更新检查回调
  OnAppUpdateCheckCallback? _onAppUpdateCheck;
  // 应用更新应用回调
  OnAppUpdateApplyCallback? _onAppUpdateApply;

  /*
   * AppModule 构造函数
   */
  AppModule(this._platform, this._appbridgenew);

  /*
   * 更新回调
   */
  void updateCallbacks({
    OnAppUpdateCheckCallback? onAppUpdateCheck,
    OnAppUpdateApplyCallback? onAppUpdateApply,
  }) {
    _onAppUpdateCheck = onAppUpdateCheck;
    _onAppUpdateApply = onAppUpdateApply;
  }

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'getStatus':
        final status = await AppbridgenewPlatform.instance.getStatus();
        return BridgeResponse.success(status);
      case 'openSettings':
        await AppbridgenewPlatform.instance.openSystemSettings(params['section'] as String?);
        return BridgeResponse.success(true);
      case 'exit':
        await AppbridgenewPlatform.instance.exitApp();
        return BridgeResponse.success(true);
      case 'minimize':
        await AppbridgenewPlatform.instance.minimizeApp();
        return BridgeResponse.success(true);
      case 'update.check':
        if (_onAppUpdateCheck != null) {
          return await _onAppUpdateCheck!();
        }
        return BridgeResponse.error(-1, '应用未提供 onAppUpdateCheck 处理器');
      case 'update.apply':
        final url = params['url'] as String?;
        if (_onAppUpdateApply != null) {
          return await _onAppUpdateApply!(url);
        }
        return BridgeResponse.error(-1, '应用未提供 onAppUpdateApply 处理器');

      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'getStatus',
      'openSettings',
      'exit',
      'minimize',
      'update.check',
      'update.apply',
    ];
  }
}
