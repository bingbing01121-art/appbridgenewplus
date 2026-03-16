/// 该文件定义了 AppBridge 的存储模块 [StorageModule]。
/// 此模块提供了 H5 页面与原生应用交互的持久化数据存储功能，
/// 允许 H5 页面设置、获取、移除和清除存储在 `SharedPreferences` 中的数据。
/// 支持为存储项设置过期时间 (TTL)。
library;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';
import '../../appbridgenew.dart';

/// 存储模块
class StorageModule extends BaseModule {
  /// StorageModule 构造函数
  StorageModule();

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'get':
        return await _get(params);
      case 'set':
        return await _set(params);
      case 'remove':
        return await _remove(params);
      case 'clear':
        return await _clear(params);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'storage.get',
      'storage.set',
      'storage.remove',
      'storage.clear',
    ];
  }

  /// 获取存储值
  Future<BridgeResponse> _get(Map<String, dynamic> params) async {
    final key = params['key'] as String?;
    if (key == null) {
      return BridgeResponse.error(-1, '获取存储值需要 key。');
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final value = prefs.get(key);
      if (value != null) {
        final expiryKey = '${key}_expiry';
        final expiryTime = prefs.getInt(expiryKey);
        if (expiryTime != null && DateTime.now().millisecondsSinceEpoch > expiryTime) {
          await prefs.remove(key);
          await prefs.remove(expiryKey);
          return BridgeResponse.success(null);
        }
        return BridgeResponse.success(value);
      }
      return BridgeResponse.success(null);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /// 设置存储值
  Future<BridgeResponse> _set(Map<String, dynamic> params) async {
    final key = params['key'] as String?;
    final value = params['value'];
    final ttlSec = params['ttlSec'] as int?;

    if (key == null || value == null) {
      return BridgeResponse.error(-1, '设置存储值需要 key 和 value。');
    }

    try {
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
      return BridgeResponse.success(result);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /// 移除存储值
  Future<BridgeResponse> _remove(Map<String, dynamic> params) async {
    final key = params['key'] as String?;
    if (key == null) {
      return BridgeResponse.error(-1, '移除存储值需要 key。');
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final expiryKey = '${key}_expiry';
      await prefs.remove(expiryKey);
      final result = await prefs.remove(key);
      return BridgeResponse.success(result);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /// 清除存储
  Future<BridgeResponse> _clear(Map<String, dynamic> params) async {
    final scope = params['scope'] as String? ?? 'all';
    try {
      if (scope == 'webview') {
        final result = await Appbridgenew().clearCache('webview');
        return BridgeResponse.success(result);
      } else if (scope == 'app') {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final result = await prefs.clear();
        // 同时清理一些应用级别的原生缓存
        await Appbridgenew().clearCache('app');
        return BridgeResponse.success(result);
      } else if (scope == 'all') {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.clear();
        final result = await Appbridgenew().clearCache(null); // 清理所有
        return BridgeResponse.success(result);
      } else {
        return BridgeResponse.error(-1, '不支持的清除范围: $scope');
      }
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }
}
