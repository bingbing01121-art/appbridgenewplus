/// 该文件定义了 AppBridge 的直播模块 [LiveModule]。
/// 此模块提供了 H5 页面与原生应用交互的直播相关功能，
/// 包括开始/停止/播放/暂停直播流、设置静音、发送聊天消息和发送礼物。
/// 它还处理直播角色的选择（主播或观众）以及必要的摄像头、麦克风和蓝牙权限检查。
library;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';
import '../../appbridgenewplus_platform_interface.dart';
import '../../webrtc_live/broadcaster_screen.dart';
import '../../webrtc_live/viewer_page.dart';
import '../../event_service.dart';

// 事件发送器类型定义
typedef EventEmitter = Future<void> Function(String event, dynamic payload);

/*
 * 直播模块实现
 */
class LiveModule extends BaseModule {
  // 事件发送器
  final EventEmitter eventEmitter;

  /*
   * LiveModule 构造函数
   */
  LiveModule(this.eventEmitter);

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'start':
        return await _startLive(params);
      case 'stop':
        return await _stopLive(params);
      case 'play':
        return await _playLive(params);
      case 'pause':
        return await _pauseLive(params);
      case 'mute':
        return await _mute(params);
      case 'sendChatMessage':
        return await _sendChatMessage(params);
      case 'sendGift':
        return await _sendGift(params);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'live.start',
      'live.stop',
      'live.play',
      'live.pause',
      'live.mute',
      'live.sendChatMessage',
      'live.sendGift',
    ];
  }

  /*
   * 开始直播
   */
  Future<BridgeResponse> _startLive(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final url = params['url'] as String?;
    final config = params['config'] as String?;
    if (id == null || url == null) {
      return BridgeResponse.error(-1, '开始直播需要直播 ID 和 URL。');
    }
    try {
      final result = await AppbridgenewPlatform.instance
          .initLiveStream(id, url, config: config);
      eventEmitter('live.ready', {'id': id, 'message': '直播流已初始化并准备就绪。'});
      return BridgeResponse.success(result);
    } catch (e) {
      return BridgeResponse.error(-1, '开始直播失败: $e');
    }
  }

  /*
   * 停止直播
   */
  Future<BridgeResponse> _stopLive(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    if (id == null) {
      return BridgeResponse.error(-1, '停止直播需要直播 ID。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.stopLiveStream(id);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '停止直播失败: $e');
    }
  }

  /*
   * 播放直播
   */
  Future<BridgeResponse> _playLive(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    if (id == null) {
      return BridgeResponse.error(-1, '播放直播需要直播 ID。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.playLiveStream(id);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '播放直播失败: $e');
    }
  }

  /*
   * 暂停直播
   */
  Future<BridgeResponse> _pauseLive(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    if (id == null) {
      return BridgeResponse.error(-1, '暂停直播需要直播 ID。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.pauseLiveStream(id);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '暂停直播失败: $e');
    }
  }

  /*
   * 静音
   */
  Future<BridgeResponse> _mute(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final muted = params['muted'] as bool?;
    if (id == null || muted == null) {
      return BridgeResponse.error(-1, '静音需要直播 ID 和静音状态。');
    }
    try {
      final result =
          await AppbridgenewPlatform.instance.muteLiveStream(id, muted);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '设置直播静音状态失败: $e');
    }
  }

  /*
   * 发送聊天消息
   */
  Future<BridgeResponse> _sendChatMessage(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final message = params['message'] as String?;
    if (id == null || message == null) {
      return BridgeResponse.error(-1, '发送聊天消息需要直播 ID 和消息。');
    }
    try {
      final result =
          await AppbridgenewPlatform.instance.sendChatMessage(id, message);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '发送聊天消息失败: $e');
    }
  }

  /*
   * 发送礼物
   */
  Future<BridgeResponse> _sendGift(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final giftId = params['giftId'] as String?;
    final count = params['count'] as int?;
    if (id == null || giftId == null || count == null) {
      return BridgeResponse.error(-1, '发送礼物需要直播 ID、礼物 ID 和数量。');
    }
    try {
      final result =
          await AppbridgenewPlatform.instance.sendGift(id, giftId, count);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '发送礼物失败: $e');
    }
  }

  /*
   * 显示直播角色选择
   */
  Future<BridgeResponse> showLiveRoleSelection(BuildContext? context) async {
    if (context == null) {
      return BridgeResponse.error(-1, '直播操作需要有效的 BuildContext。');
    }

    final String? selectedRole = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  '选择直播角色',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
              ),
              ListTile(
                title: const Center(child: Text('主播')),
                onTap: () {
                  Navigator.of(sheetContext).pop('broadcaster');
                },
              ),
              ListTile(
                title: const Center(child: Text('观众')),
                onTap: () {
                  Navigator.of(sheetContext).pop('viewer');
                },
              ),
              ListTile(
                title: const Center(child: Text('取消')),
                onTap: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        );
      },
    );

    if (selectedRole == 'broadcaster') {
      final granted = await _checkCameraAndMicPermissions(context);
      if (granted) {
        Navigator.of(context).push(
            MaterialPageRoute(builder: (context) => const BroadcasterScreen()));
        EventService().addLog('进入主播直播间');
        return BridgeResponse.success({'role': 'broadcaster'});
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法开始直播: 摄像头或麦克风权限未授予。')),
        );
        return BridgeResponse.error(-1, '未授予摄像头或麦克风权限。');
      }
    } else if (selectedRole == 'viewer') {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (context) => const ViewerPage()));
      EventService().addLog('进入观众直播间');
      return BridgeResponse.success({'role': 'viewer'});
    } else {
      return BridgeResponse.success({'role': 'canceled'});
    }
  }

  /*
   * 检查摄像头和麦克风权限
   */
  Future<bool> _checkCameraAndMicPermissions(BuildContext context) async {
    PermissionStatus cameraStatus = await Permission.camera.status;
    PermissionStatus microphoneStatus = await Permission.microphone.status;

    if (cameraStatus.isDenied || cameraStatus.isPermanentlyDenied) {
      cameraStatus = await Permission.camera.request();
    }
    if (microphoneStatus.isDenied || microphoneStatus.isPermanentlyDenied) {
      microphoneStatus = await Permission.microphone.request();
    }

    if (cameraStatus.isGranted && microphoneStatus.isGranted) {
      return true;
    } else {
      if (cameraStatus.isPermanentlyDenied ||
          microphoneStatus.isPermanentlyDenied) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text("权限请求"),
            content: const Text("直播需要摄像头和麦克风权限。请前往设置开启。"),
            actions: <Widget>[
              TextButton(
                child: const Text("取消"),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              TextButton(
                child: const Text("前往设置"),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  openAppSettings();
                },
              ),
            ],
          ),
        );
      }
      return false;
    }
  }
}
