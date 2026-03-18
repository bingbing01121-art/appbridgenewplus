/// 该文件定义了 AppBridge 的事件模块 [EventsModule]。
/// 此模块提供了 H5 页面与原生应用交互的事件订阅、触发和取消订阅功能。
/// 它允许 H5 页面监听原生应用发出的事件，同时也可以向原生应用触发自定义事件，
/// 从而实现双向的事件通信机制。
library;

import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:webview_flutter/webview_flutter.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';

/*
 * Events模块实现
 */
class EventsModule extends BaseModule {
  // WebView 控制器
  WebViewController? _webViewController;

  // 存储事件监听器。键：事件名称，值：回调 ID 到处理函数（JS 函数引用）的映射
  final Map<String, Map<String, String>> _eventListeners = {};

  // 用于生成唯一回调 ID 的计数器
  int _callbackIdCounter = 0;

  /*
   * EventsModule 构造函数
   */
  EventsModule(this._webViewController);

  /*
   * 更新 WebView 控制器
   */
  void updateWebViewController(WebViewController? controller) {
    _webViewController = controller;
  }

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'on':
        return await _on(params);
      case 'once':
        return await _once(params);
      case 'emit':
        return await _emit(params);
      case 'off':
        return await _off(params);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'events.on',
      'events.once',
      'events.emit',
      'events.off',
    ];
  }

  /*
   * 注册事件监听器
   */
  Future<BridgeResponse> _on(Map<String, dynamic> params) async {
    final event = params['event'] as String?;
    final jsHandler = params['handler'] as String?;

    if (event == null || jsHandler == null) {
      return BridgeResponse.error(-1, '事件名称和处理程序是必需的');
    }

    final callbackId = 'flutter_cb_${_callbackIdCounter++}';
    _eventListeners.putIfAbsent(event, () => {});
    _eventListeners[event]![callbackId] = jsHandler;

    final unsubscribeJs = '''
      (function() {
        const callbackId = '$callbackId';
        const event = '$event';
        return function() {
          if (window.AppBridgeChannel) {
            window.AppBridgeChannel.postMessage(JSON.stringify({
              method: 'events.off',
              params: { event: event, callbackId: callbackId }
            }));
          } else {
            console.error('AppBridgeChannel is not defined in WebView.');
          }
        };
      })()
    ''';
    return BridgeResponse.success({'off': unsubscribeJs});
  }

  /*
   * 注册一次性事件监听器
   */
  Future<BridgeResponse> _once(Map<String, dynamic> params) async {
    final event = params['event'] as String?;
    final jsHandler = params['handler'] as String?;

    if (event == null || jsHandler == null) {
      return BridgeResponse.error(-1, '事件名称和处理程序是必需的');
    }

    final callbackId = 'flutter_cb_once_${_callbackIdCounter++}';
    _eventListeners.putIfAbsent(event, () => {});
    _eventListeners[event]![callbackId] = jsHandler;

    final wrappedJsHandler = '''
      (function() {
        const originalHandler = $jsHandler;
        const callbackId = '$callbackId';
        const event = '$event';
        return function(payload) {
          originalHandler(payload);
          if (window.AppBridgeChannel) {
            window.AppBridgeChannel.postMessage(JSON.stringify({
              method: 'events.off',
              params: { event: event, callbackId: callbackId }
            }));
          } else {
            console.error('AppBridgeChannel is not defined in WebView.');
          }
        };
      })();
    ''';
    _eventListeners[event]![callbackId] = wrappedJsHandler;

    final unsubscribeJs = '''
      (function() {
        const callbackId = '$callbackId';
        const event = '$event';
        return function() {
          if (window.AppBridgeChannel) {
            window.AppBridgeChannel.postMessage(JSON.stringify({
              method: 'events.off',
              params: { event: event, callbackId: callbackId }
            }));
          } else {
            console.error('AppBridgeChannel is not defined in WebView.');
          }
        };
      })()
    ''';
    return BridgeResponse.success({'off': unsubscribeJs});
  }

  /*
   * 发射事件
   */
  Future<BridgeResponse> _emit(Map<String, dynamic> params) async {
    final event = params['event'] as String?;

    if (event == null) {
      return BridgeResponse.error(-1, '事件名称是必需的');
    }

    if (_eventListeners.containsKey(event)) {
      for (final callbackId in _eventListeners[event]!.keys) {
        final jsHandler = _eventListeners[event]![callbackId];
        if (jsHandler != null) {
          await _webViewController?.runJavaScript(
            '''
            (function() {
              const handler = $jsHandler;
              handler(${jsonEncode(params['payload'])});
            })();
          ''',
          );
        }
      }
    }
    return BridgeResponse.success(true);
  }

  /*
   * 移除事件监听器
   */
  Future<BridgeResponse> _off(Map<String, dynamic> params) async {
    final event = params['event'] as String?;
    final callbackId = params['callbackId'] as String?;

    if (event == null || callbackId == null) {
      return BridgeResponse.error(-1, '事件名称和回调 ID 是必需的');
    }

    _eventListeners[event]?.remove(callbackId);
    return BridgeResponse.success(true);
  }
}
