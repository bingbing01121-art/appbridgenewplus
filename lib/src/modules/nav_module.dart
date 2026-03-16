/// 该文件定义了 AppBridge 的导航模块 [NavModule]。
/// 此模块提供了 H5 页面与原生应用交互的导航控制功能，
/// 允许 H5 页面打开新的原生或 Web 页面、关闭当前页面、替换当前页面、
/// 设置导航栏标题以及控制导航栏的显示和样式。
library;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/bridge_response.dart';
import 'base_module.dart';
import '../../appbridgenew.dart';

// 加载 URL 的回调类型定义
typedef LoadUrlCallback = Future<void> Function(String url, String? title);

/*
 * 导航模块实现
 */
class NavModule extends BaseModule {
  /*
   * 公共方法：打开新页面
   */
  Future<BridgeResponse> open({required String url, String? title}) async {
    return await _open({'url': url, 'title': title});
  }

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'open':
        return await _open(params);
      case 'close':
        return await _close(params);
      case 'replace':
        return await _replace(params);
      case 'setTitle':
        return await _setTitle(params);
      case 'setBars':
        return await _setBars(params);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'nav.open',
      'nav.close',
      'nav.replace',
      'nav.setTitle',
      'nav.setBars',
    ];
  }

  /*
   * 打开新页面
   */
  Future<BridgeResponse> _open(Map<String, dynamic> params) async {
    final url = params['url'] as String?;
    final title = params['title'] as String? ?? '新页面';
    final inExternal = params['inExternal'] as bool? ?? false;
    final modal = params['modal'] as bool? ?? false;

    if (url == null || url.isEmpty) {
      return BridgeResponse.error(-1, 'URL 不能为空');
    }

    if (inExternal) {
      if (await canLaunchUrl(Uri.parse(url))) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        return BridgeResponse.success(true);
      } else {
        return BridgeResponse.error(-1, '无法在外部启动 $url。');
      }
    }

    Appbridgenew().emitEvent('app.pause', {});

    if (Appbridgenew().mainContext == null) {
      return BridgeResponse.error(
          -1, '主上下文不可用于导航。');
    }

    Appbridgenew().onNavOpen?.call(url);

    return BridgeResponse.success(true);
  }

  /*
   * 关闭页面
   */
  Future<BridgeResponse> _close(Map<String, dynamic> params) async {
    final steps = params['steps'] as int? ?? 1;

    if (Appbridgenew().mainContext == null) {
      return BridgeResponse.error(
          -1, '主上下文不可用于导航。');
    }

    Appbridgenew().onNavClose?.call();

    if (!Appbridgenew().mainContext!.mounted) {
      return BridgeResponse.error(
          -1, '主上下文未挂载，无法执行导航操作。');
    }

    final navigator = Navigator.of(Appbridgenew().mainContext!);

    if (steps == -1) {
      navigator.popUntil((route) => route.isFirst);
    } else {
      int count = 0;
      navigator.popUntil((route) {
        return count++ == steps || route.isFirst;
      });
    }

    return BridgeResponse.success(true);
  }

  /*
   * 替换页面
   */
  Future<BridgeResponse> _replace(Map<String, dynamic> params) async {
    final url = params['url'] as String?;

    if (url == null || url.isEmpty) {
      return BridgeResponse.error(-1, 'URL 不能为空');
    }

    final currentController = Appbridgenew().currentWebViewController;
    if (currentController == null) {
      return BridgeResponse.error(-1, '没有激活的 WebView 控制器。');
    }

    try {
      if (url.startsWith('packages/') || url.endsWith('.html')) {
        await currentController.loadFlutterAsset(url);
      } else {
        await currentController.loadRequest(Uri.parse(url));
      }
      return BridgeResponse.success(true);
    } catch (e) {
      return BridgeResponse.error(-1, '替换 WebView 内容失败: $e');
    }
  }

  /*
   * 设置标题
   */
  Future<BridgeResponse> _setTitle(Map<String, dynamic> params) async {
    final title = params['title'] as String?;
    final subtitle = params['subtitle'] as String?;

    if (title == null) {
      return BridgeResponse.error(
          400, 'nav.setTitle 需要 title 参数');
    }
    Appbridgenew().onNavSetTitle?.call(title, subtitle);
    return BridgeResponse.success();
  }

  /*
   * 设置状态栏和导航栏
   */
  Future<BridgeResponse> _setBars(Map<String, dynamic> params) async {
    final hidden = params['hidden'] as bool?;
    final color = params['color'] as String?;
    final style = params['style'] as String?;

    Appbridgenew().onNavSetBars?.call(hidden, color, style);
    return BridgeResponse.success();
  }
}
