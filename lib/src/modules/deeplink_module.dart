/// 该文件定义了 AppBridge 的深层链接模块 [DeepLinkModule]。
/// 此模块提供了 H5 页面与原生应用交互的 DeepLink 相关功能，
/// 允许 H5 页面打开或解析 DeepLink。
/// 它通过 `AppbridgenewPlatform.instance` 调用原生平台方法来实现这些功能。
library;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/bridge_response.dart';
import 'base_module.dart';
import 'ui_module.dart';
import '../../appbridgenew_platform_interface.dart';

/*
 * 深层链接模块
 */
class DeepLinkModule extends BaseModule {
  // 平台通道
  final MethodChannel _platformChannel;

  /*
   * DeepLinkModule 构造函数
   */
  DeepLinkModule(UIModule? uiModule)
      : _platformChannel =
            const MethodChannel('com.example.appbridgenew/deeplink');

  /*
   * 更新 UI 模块
   */
  void updateUIModule(UIModule uiModule) {}

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    try {
      switch (action) {
        case 'open':
          final url = params['url'] as String?;
          if (url != null) {
            final bool? result =
                await AppbridgenewPlatform.instance.openDeepLink(url);
            return BridgeResponse.success(result ?? false);
          }
          return BridgeResponse.error(-1, 'URL is null');
        case 'parse':
          String? url = params['url'] as String?;
          
          // 如果没有传入 URL，则弹出一个输入框让用户输入 (与 Android 体验保持一致)
          if ((url == null || url.isEmpty) && context != null) {
            final TextEditingController controller = TextEditingController(text: 'appbridge://product?id=123&from=h5');
            final String? inputUrl = await showDialog<String>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('解析 DeepLink'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('请输入要解析的 URL:'),
                    TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        hintText: 'scheme://host/path?query',
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('取消'),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(controller.text),
                    child: const Text('解析'),
                  ),
                ],
              ),
            );
            
            if (inputUrl == null || inputUrl.isEmpty) {
              return BridgeResponse.error(-1, '用户取消了输入或输入为空');
            }
            url = inputUrl;
          }

          final Map<String, dynamic>? result = await AppbridgenewPlatform
              .instance
              .parseDeepLink(url: url);
          return BridgeResponse.success(result);
        default:
          return BridgeResponse.error(-1, '未知操作: $action');
      }
    } on PlatformException catch (e) {
      return BridgeResponse.error(int.parse(e.code), e.message ?? '未知错误');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'deeplink.open',
      'deeplink.parse',
    ];
  }

  /*
   * 释放资源
   */
  void dispose() {}
}
