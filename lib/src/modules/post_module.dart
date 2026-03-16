/// 该文件定义了 AppBridge 的帖子模块 [PostModule]。
/// 此模块提供了 H5 页面与帖子阅读器交互的功能，
/// 主要用于打开帖子阅读器页面，并处理相关的操作请求。
/// 这些操作在 Flutter 侧会委托给 `PostReaderPage` 进行处理。
import 'package:appbridgenewplus/appbridgenew_platform_interface.dart';
import 'package:flutter/material.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';
import '../ui/post_reader_page.dart';

// 加载 URL 的回调类型定义
typedef LoadUrlCallback = Future<void> Function(String url, String? title);

/*
 * 帖子模块实现
 */
class PostModule extends BaseModule {
  // 加载 URL 的回调
  LoadUrlCallback? onLoadUrl;

  /*
   * PostModule 构造函数
   */
  PostModule({this.onLoadUrl});

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'open':
        return await _openPost(params, context);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'post.open',
    ];
  }

  /*
   * 打开帖子
   */
  Future<BridgeResponse> _openPost(Map<String, dynamic> params, BuildContext? context) async {
    final id = params['id'] as String?;
    final url = params['url'] as String?;
    final title = params['title'] as String?;

    if (id == null || url == null) {
      return BridgeResponse.error(-1, '打开帖子需要帖子 ID 和 URL。');
    }
    if (context == null) {
      return BridgeResponse.error(-1, '打开 PostReaderPage 需要 BuildContext。');
    }

    try {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PostReaderPage(
            postId: id,
            postUrl: url,
            postTitle: title ?? '帖子详情',
          ),
        ),
      );
      return BridgeResponse.success({'status': 'launched', 'id': id});
    } catch (e) {
      return BridgeResponse.error(-1, '打开帖子失败: $e');
    }
  }
}
