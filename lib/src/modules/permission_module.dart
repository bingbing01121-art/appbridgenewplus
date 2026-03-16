/// 该文件定义了 AppBridge 的权限模块 [PermissionModule]。
/// 此模块提供了 H5 页面与原生应用交互的权限管理功能，
/// 允许 H5 页面检查应用是否具有特定权限、请求用户授予权限，
/// 或确保权限已被授予，如果未授予，则引导用户打开应用设置。
/// 它利用 `permission_handler` 插件实现这些功能。
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';
import '../../appbridgenew.dart';

// 事件发送器类型定义
typedef EventEmitter = Future<void> Function(String event, dynamic payload);

/*
 * 权限模块实现
 */
class PermissionModule extends BaseModule {
  // 事件发送器
  final EventEmitter _eventEmitter;

  /*
   * PermissionModule 构造函数
   */
  PermissionModule(this._eventEmitter);

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'check':
        return await _check(params);
      case 'request':
        return await _request(params);
      case 'ensure':
        return await _ensure(params);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'permission.check',
      'permission.request',
      'permission.ensure',
    ];
  }

  /*
   * 检查权限
   */
  Future<BridgeResponse> _check(Map<String, dynamic> params) async {
    try {
      final dynamic nameParam = params['name'];
      String? name;
      if (nameParam is String) {
        name = nameParam;
      } else if (nameParam is Map<String, dynamic>) {
        name = nameParam['name'] as String?;
      }
  
      if (name == null) {
        return BridgeResponse.error(-1, '权限名称是必需的');
      }
      final permission = _getPermission(name);
      final status = await permission.status;
      return BridgeResponse.success(status.isGranted);
    } catch (e, stack) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 请求权限
   */
  Future<BridgeResponse> _request(Map<String, dynamic> params) async {
    try {
      final dynamic nameParam = params['name'];
      String? name;
      if (nameParam is String) {
        name = nameParam;
      } else if (nameParam is Map<String, dynamic>) {
        name = nameParam['name'] as String?;
      }
  
      if (name == null) {
        return BridgeResponse.error(-1, '权限名称是必需的');
      }

      final permission = _getPermission(name);
      final status = await permission.request();

      if (status.isPermanentlyDenied) {
        openAppSettings();
      }
      return BridgeResponse.success(status.isGranted);
    } catch (e, stack) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 确保权限
   */
  Future<BridgeResponse> _ensure(Map<String, dynamic> params) async {
    try {
      final nameParam = params['name'];
      String? name;
      if (nameParam is String) {
        name = nameParam;
      } else if (nameParam is Map<String, dynamic>) {
        name = nameParam['name'] as String?;
      }
      if (name == null) {
        return BridgeResponse.error(-1, '权限名称是必需的');
      }

      final permission = _getPermission(name);
      PermissionStatus status = await permission.status;

      if (name == 'notifications') {
        if (status.isGranted) {
          return BridgeResponse.success(true);
        } else if (status.isDenied || status.isPermanentlyDenied) {
          openAppSettings();
          return BridgeResponse.success(false);
        } else {
          status = await permission.request();
          if (status.isGranted) {
            return BridgeResponse.success(true);
          } else {
            openAppSettings();
            return BridgeResponse.success(false);
          }
        }
      } else if (name == 'camera') {
        if (!status.isGranted) {
          status = await permission.request();
        }

        if (status.isGranted) {
          try {
            final ImagePicker picker = ImagePicker();
            final XFile? image = await picker.pickImage(source: ImageSource.camera);
            if (image != null) {
              return BridgeResponse.success({'path': image.path});
            } else {
              return BridgeResponse.success({'path': null, 'cancelled': true});
            }
          } catch (e, stack) {
            return BridgeResponse.error(-1, '选择图片出错: $e');
          }
        } else {
          await openAppSettings();
          return BridgeResponse.success(false);
        }
      } else {
        if (!status.isGranted) {
          status = await permission.request();
        }
        return BridgeResponse.success(status.isGranted);
      }
    } catch (e, stack) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取权限
   */
  Permission _getPermission(String name) {
    switch (name) {
      case 'camera':
        return Permission.camera;
      case 'photo':
        return Permission.photos;
      case 'mic':
        return Permission.microphone;
      case 'location':
        return Permission.location;
      case 'bluetooth':
        return Permission.bluetooth;
      case 'notifications':
        return Permission.notification;
      case 'storage':
        return Permission.storage;
      case 'contacts':
        return Permission.contacts;
      case 'sms':
        return Permission.sms;
      case 'phone':
        return Permission.phone;
      case 'nfc':
        return Permission.unknown;
      case 'biometric':
        return Permission.sensors;
      default:
        throw Exception('未知权限: $name');
    }
  }
}
