/// 该文件定义了 AppBridge 的视频模块 [VideoModule]。
/// 此模块提供了 H5 页面与原生应用交互的视频播放功能，
/// 包括打开视频播放器、播放、暂停、快进/快退、停止、设置音量和设置播放速率。
/// 它通过 `AppbridgenewPlatform.instance` 调用原生平台方法来实现这些功能。
library;

import 'package:flutter/material.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';
import '../../appbridgenewplus_platform_interface.dart';

/*
 * 视频模块实现
 */
class VideoModule extends BaseModule {
  /*
   * VideoModule 构造函数
   */
  VideoModule();

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'open':
        return await _openVideo(params);
      case 'play':
        return await _play(params);
      case 'pause':
        return await _pause(params);
      case 'seek':
        return await _seek(params);
      case 'stop':
        return await _stop(params);
      case 'setVolume':
        return await _setVolume(params);
      case 'setPlaybackRate':
        return await _setPlaybackRate(params);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'video.open',
      'video.play',
      'video.pause',
      'video.seek',
      'video.stop',
      'video.setVolume',
      'video.setPlaybackRate',
    ];
  }

  /*
   * 打开视频
   */
  Future<BridgeResponse> _openVideo(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final url = params['url'] as String?;
    final title = params['title'] as String?;

    if (id == null || url == null) {
      return BridgeResponse.error(-1, '打开视频需要视频 ID 和 URL。');
    }

    try {
      final result = await AppbridgenewPlatform.instance
          .initVideoPlayer(id, url, title: title);
      return BridgeResponse.success(result);
    } catch (e) {
      return BridgeResponse.error(-1, '打开视频失败: $e');
    }
  }

  /*
   * 播放视频
   */
  Future<BridgeResponse> _play(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    if (id == null) {
      return BridgeResponse.error(-1, '播放视频需要视频 ID。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.playVideo(id);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '播放视频失败: $e');
    }
  }

  /*
   * 暂停视频
   */
  Future<BridgeResponse> _pause(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    if (id == null) {
      return BridgeResponse.error(-1, '暂停视频需要视频 ID。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.pauseVideo(id);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '暂停视频失败: $e');
    }
  }

  /*
   * 快进/快退视频
   */
  Future<BridgeResponse> _seek(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final positionMs = params['positionMs'] as int?;
    if (id == null || positionMs == null) {
      return BridgeResponse.error(-1, '快进/快退视频需要视频 ID 和时间（毫秒）。');
    }
    try {
      final result =
          await AppbridgenewPlatform.instance.seekVideo(id, positionMs);
      super.emitEvent(
        'player.seek',
        {
          'id': id,
          'positionMs': positionMs,
        },
      );
      emitEvent(
        'player.seek',
        {
          'id': id,
          'positionMs': positionMs,
        },
      );
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '快进/快退视频失败: $e');
    }
  }

  /*
   * 停止视频
   */
  Future<BridgeResponse> _stop(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    if (id == null) {
      return BridgeResponse.error(-1, '停止视频需要视频 ID。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.stopVideo(id);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '停止视频失败: $e');
    }
  }

  /*
   * 设置视频音量
   */
  Future<BridgeResponse> _setVolume(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final volume = params['volume'] as double?;
    if (id == null || volume == null) {
      return BridgeResponse.error(-1, '设置音量需要视频 ID 和音量。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.setVolume(id, volume);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '设置视频音量失败: $e');
    }
  }

  /*
   * 设置视频播放速率
   */
  Future<BridgeResponse> _setPlaybackRate(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final rate = params['rate'] as double?;
    if (id == null || rate == null) {
      return BridgeResponse.error(-1, '设置播放速率需要视频 ID 和速率。');
    }
    try {
      final result =
          await AppbridgenewPlatform.instance.setPlaybackRate(id, rate);
      super.emitEvent(
        'player.rate.change',
        {
          'id': id,
          'rate': rate,
        },
      );
      emitEvent(
        'player.rate.change',
        {
          'id': id,
          'rate': rate,
        },
      );
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '设置视频播放速率失败: $e');
    }
  }
}
