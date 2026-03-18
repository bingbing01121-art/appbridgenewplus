/// 该文件定义了 AppBridge 的小说模块 [NovelModule]。
/// 此模块提供了 H5 页面与小说阅读器交互的功能，
/// 主要用于打开小说阅读器页面，并处理相关的操作请求，
/// 如翻页、设置字体大小、设置主题、添加和删除书签等。
/// 这些操作在 Flutter 侧通常会委托给 `NovelReaderPage` 进行处理。
library;

import 'package:flutter/material.dart';
import 'base_module.dart';
import '../../appbridgenewplus_platform_interface.dart';
import '../../appbridgenewplus.dart';

/*
 * 小说模块实现
 */
class NovelModule extends BaseModule {
  /*
   * NovelModule 构造函数
   */
  NovelModule();

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'open':
        return await _openNovel(params);
      case 'turnPage':
        return await _turnPage(params);
      case 'setFontSize':
        return await _setFontSize(params);
      case 'setTheme':
        return await _setTheme(params);
      case 'addBookmark':
        return await _addBookmark(params);
      case 'removeBookmark':
        return await _removeBookmark(params);
      default:
        return BridgeResponse.error(-1, '未知小说操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'novel.open',
      'novel.turnPage',
      'novel.setFontSize',
      'novel.setTheme',
      'novel.addBookmark',
      'novel.removeBookmark',
    ];
  }

  /*
   * 打开小说
   */
  Future<BridgeResponse> _openNovel(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final url = params['url'] as String?;
    final title = params['title'] as String?;

    if (id == null || url == null) {
      return BridgeResponse.error(-1, '打开小说需要小说 ID 和 URL。');
    }

    try {
      Appbridgenew().setNovelReaderActive(true);
      final result = await AppbridgenewPlatform.instance
          .initNovelReader(id, url, title: title);
      return BridgeResponse.success(result);
    } catch (e) {
      return BridgeResponse.error(-1, '打开小说失败: $e');
    }
  }

  /*
   * 翻页
   */
  Future<BridgeResponse> _turnPage(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final direction = params['direction'] as String?;
    if (id == null || direction == null) {
      return BridgeResponse.error(-1, '翻页需要小说 ID 和方向。');
    }
    try {
      final result =
          await AppbridgenewPlatform.instance.turnPage(id, direction);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '翻页失败: $e');
    }
  }

  /*
   * 设置字体大小
   */
  Future<BridgeResponse> _setFontSize(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final size = params['size'] as double?;
    if (id == null || size == null) {
      return BridgeResponse.error(-1, '设置字体大小需要小说 ID 和字体大小。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.setFontSize(id, size);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '设置字体大小失败: $e');
    }
  }

  /*
   * 设置主题
   */
  Future<BridgeResponse> _setTheme(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final theme = params['theme'] as String?;
    if (id == null || theme == null) {
      return BridgeResponse.error(-1, '设置主题需要小说 ID 和主题。');
    }
    try {
      final result = await AppbridgenewPlatform.instance.setTheme(id, theme);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '设置主题失败: $e');
    }
  }

  /*
   * 添加书签
   */
  Future<BridgeResponse> _addBookmark(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final bookmark = params['bookmark'] as Map<String, dynamic>?;
    if (id == null || bookmark == null) {
      return BridgeResponse.error(-1, '添加书签需要小说 ID 和书签。');
    }
    try {
      final result =
          await AppbridgenewPlatform.instance.addBookmark(id, bookmark);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '添加书签失败: $e');
    }
  }

  /*
   * 移除书签
   */
  Future<BridgeResponse> _removeBookmark(Map<String, dynamic> params) async {
    final id = params['id'] as String?;
    final bookmarkId = params['bookmarkId'] as String?;
    if (id == null || bookmarkId == null) {
      return BridgeResponse.error(-1, '移除书签需要小说 ID 和书签 ID。');
    }
    try {
      final result =
          await AppbridgenewPlatform.instance.removeBookmark(id, bookmarkId);
      return BridgeResponse.success(result ?? false);
    } catch (e) {
      return BridgeResponse.error(-1, '移除书签失败: $e');
    }
  }
}
