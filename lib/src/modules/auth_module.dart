/// 该文件定义了 AppBridge 的认证模块 [AuthModule]。
/// 此模块提供了 H5 页面与原生应用交互的认证相关功能，
/// 例如获取当前用户的身份验证令牌 (token) 和刷新令牌。
/// 它通过调用 `AppbridgenewPlatform.instance` 提供的方法来与原生平台进行通信。
library;

import 'package:flutter/material.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';
import '../../appbridgenewplus_platform_interface.dart';

/*
 * Auth模块实现
 */
class AuthModule extends BaseModule {
  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'getToken':
        return await _getToken();
      case 'refreshToken':
        return await _refreshToken();
      default:
        return BridgeResponse.error(-1, 'Unknown action: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'auth.getToken',
      'auth.refreshToken',
    ];
  }

  /*
   * 获取令牌
   */
  Future<BridgeResponse> _getToken() async {
    try {
      final Map<String, dynamic> token =
          await AppbridgenewPlatform.instance.getToken();
      return BridgeResponse.success(token);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 刷新令牌
   */
  Future<BridgeResponse> _refreshToken() async {
    try {
      final Map<String, dynamic> token =
          await AppbridgenewPlatform.instance.refreshToken();
      return BridgeResponse.success(token);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }
}
