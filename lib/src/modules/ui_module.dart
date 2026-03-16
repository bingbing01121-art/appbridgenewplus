/// 该文件定义了 AppBridge 的 UI 模块 [UIModule]。
/// 此模块提供了 H5 页面与原生应用交互的各种 UI 组件和反馈机制，
/// 包括显示 Toast 消息、Alert 弹窗、Confirm 弹窗、ActionSheet 底部弹窗、
/// 加载指示器，以及触发触觉反馈和获取安全区域信息。
/// 它封装了 Flutter 原生 UI 组件的调用。
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'base_module.dart';
import '../models/bridge_response.dart';
import '../../appbridgenew.dart';

/*
 * UI模块实现
 */
class UIModule extends BaseModule {
  // 用于管理多个加载覆盖的地图
  final Map<String, OverlayEntry> _loadingOverlays = {};
  // 用于生成唯一加载 ID 的计数器
  int _loadingIdCounter = 0;

  /*
   * UIModule 构造函数
   */
  UIModule();

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'toast':
        return await _toast(params);
      case 'alert':
        return await _alert(params);
      case 'confirm':
        return await _confirm(params);
      case 'actionSheet':
        return await _actionSheet(params);
      case 'loading':
        return await _loading(params);
      case 'haptics':
        return await _haptics(params);
      case 'safeArea':
        return await _safeArea();
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'ui.toast',
      'ui.alert',
      'ui.confirm',
      'ui.actionSheet',
      'ui.loading',
      'ui.haptics',
      'ui.safeArea',
    ];
  }

  /*
   * 显示 Toast 消息
   */
  Future<BridgeResponse> _toast(Map<String, dynamic> params) async {
    final text = params['text'] as String?;
    final durationMs = params['duration'] as int?;

    if (text == null) {
      return BridgeResponse.error(-1, 'ui.toast 需要 text 参数');
    }

    try {
      final int durationSeconds = (durationMs ?? 2000) ~/ 1000;
      Fluttertoast.showToast(
        msg: text,
        toastLength: durationSeconds <= 2 ? Toast.LENGTH_SHORT : Toast.LENGTH_LONG,
        gravity: ToastGravity.BOTTOM,
        timeInSecForIosWeb: durationSeconds,
        backgroundColor: Colors.black54,
        textColor: Colors.white,
        fontSize: 16.0,
      );
      return BridgeResponse.success(true);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 显示 Toast 消息 (公共方法)
   */
  Future<void> toast({required String message, int duration = 2000}) async {
    try {
      Fluttertoast.showToast(
        msg: message,
        toastLength: duration <= 2000 ? Toast.LENGTH_SHORT : Toast.LENGTH_LONG,
        gravity: ToastGravity.BOTTOM,
        timeInSecForIosWeb: (duration / 1000).round(),
        backgroundColor: Colors.black54,
        textColor: Colors.white,
        fontSize: 16.0,
      );
    } catch (e) {
    }
  }

  /*
   * 显示 Alert 弹窗
   */
  Future<BridgeResponse> _alert(Map<String, dynamic> params) async {
    try {
      final title = params['title'] as String?;
      final message = params['message'] as String? ?? '';
      final okText = params['okText'] as String? ?? '确定';

      final currentContext = Appbridgenew().mainContext;
      if (currentContext == null) {
        return BridgeResponse.error(
            -1, '没有可用于 UI 操作的有效 BuildContext。');
      }

      await showDialog<void>(
        context: currentContext,
        builder: (BuildContext context) {
          return AlertDialog(
            title: title != null ? Text(title) : null,
            content: Text(message),
            actions: <Widget>[
              TextButton(
                child: Text(okText),
                onPressed: () {
                  Navigator.of(context).pop();
                },
              ),
            ],
          );
        },
      );
      return BridgeResponse.success(true);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 显示 Confirm 弹窗
   */
  Future<BridgeResponse> _confirm(Map<String, dynamic> params) async {
    try {
      final title = params['title'] as String?;
      final message = params['message'] as String? ?? '';
      final okText = params['okText'] as String? ?? '确定';
      final cancelText = params['cancelText'] as String? ?? '取消';

      final currentContext = Appbridgenew().mainContext;
      if (currentContext == null) {
        return BridgeResponse.error(
            -1, '没有可用于 UI 操作的有效 BuildContext。');
      }

      final bool? result = await showDialog<bool>(
        context: currentContext,
        builder: (BuildContext context) {
          return AlertDialog(
            title: title != null ? Text(title) : null,
            content: Text(message),
            actions: <Widget>[
              TextButton(
                child: Text(cancelText),
                onPressed: () {
                  Navigator.of(context).pop(false);
                },
              ),
              TextButton(
                child: Text(okText),
                onPressed: () {
                  Navigator.of(context).pop(true);
                },
              ),
            ],
          );
        },
      );
      return BridgeResponse.success({'ok': result ?? false});
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 显示 ActionSheet
   */
  Future<BridgeResponse> _actionSheet(Map<String, dynamic> params) async {
    try {
      final title = params['title'] as String?;
      final items = params['items'] as List<dynamic>? ?? [];

      final currentContext = Appbridgenew().mainContext;
      if (currentContext == null) {
        return BridgeResponse.error(
            -1, '没有可用于 UI 操作的有效 BuildContext。');
      }

      final String? selectedId = await showModalBottomSheet<String>(
        context: currentContext,
        builder: (BuildContext sheetContext) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      title,
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                ...items.map<Widget>((item) {
                  IconData? iconData;
                  if (item['icon'] != null && _iconMap.containsKey(item['icon'])) {
                    iconData = _iconMap[item['icon']];
                  }

                  return ListTile(
                    leading: iconData != null ? Icon(iconData) : null,
                    title: Text(item['text'].toString()),
                    onTap: () => Navigator.of(sheetContext).pop(item['id'].toString()),
                  );
                }).toList(),
                ListTile(
                  title: const Text('取消'),
                  onTap: () => Navigator.of(sheetContext).pop(),
                ),
              ],
            ),
          );
        },
      );
      return BridgeResponse.success({'id': selectedId});
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  // 将字符串图标名称转换为 IconData 的辅助映射
  static const Map<String, IconData> _iconMap = {
    'home': Icons.home,
    'settings': Icons.settings,
    'info': Icons.info,
    'share': Icons.share,
    'edit': Icons.edit,
    'delete': Icons.delete,
    'add': Icons.add,
    'camera': Icons.camera_alt,
    'photo': Icons.photo,
    'favorite': Icons.favorite,
  };

  /*
   * 显示加载中
   */
  Future<BridgeResponse> _loading(Map<String, dynamic> params) async {
    try {
      final visible = params['visible'] as bool? ?? true;
      final text = params['text'] as String? ?? '加载中...';
      final id = params['id'] as String?;

      final currentContext = Appbridgenew().mainContext;
      if (currentContext == null) {
        return BridgeResponse.error(
            -1, '没有可用于 UI 操作的有效 BuildContext。');
      }

      if (visible) {
        final String currentLoadingId = id ?? 'loading_${_loadingIdCounter++}';

        if (_loadingOverlays.containsKey(currentLoadingId)) {
          return BridgeResponse.success({'id': currentLoadingId});
        }

        final OverlayEntry overlayEntry = OverlayEntry(
          builder: (context) => Stack(
            children: [
              ModalBarrier(
                dismissible: false,
                color: Colors.black.withAlpha((255 * 0.5).round()),
              ),
              Center(
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha((255 * 0.9).round()),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha((255 * 0.1).round()),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CupertinoActivityIndicator(radius: 15),
                        const SizedBox(height: 15),
                        Text(
                          text,
                          style: TextStyle(
                            fontSize: 15.0,
                            color: Colors.grey[800],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        Overlay.of(currentContext).insert(overlayEntry);
        final cancelJs = '''
          (function() {
            const loadingId = '$currentLoadingId';
            return function() {
              if (window.AppBridge && window.AppBridge.ui && window.AppBridge.ui.loading) {
                window.AppBridge.ui.loading({visible: false, id: loadingId});
              } else {
                console.warn('AppBridge.ui.loading not available to cancel loading: ' + loadingId);
              }
            };
          })();
        ''';
        _loadingOverlays[currentLoadingId] = overlayEntry;

        return BridgeResponse.success({'id': currentLoadingId, 'cancel': cancelJs});
      } else {
        if (id != null && _loadingOverlays.containsKey(id)) {
          _loadingOverlays[id]?.remove();
          _loadingOverlays.remove(id);
        } else if (_loadingOverlays.isNotEmpty) {
          final lastId = _loadingOverlays.keys.last;
          _loadingOverlays[lastId]?.remove();
          _loadingOverlays.remove(lastId);
        }
        return BridgeResponse.success(true);
      }
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 触发触觉反馈
   */
  Future<BridgeResponse> _haptics(Map<String, dynamic> params) async {
    try {
      final style = params['style'] as String? ?? 'light';
  
      switch (style) {
        case 'light':
          HapticFeedback.lightImpact();
          break;
        case 'medium':
          HapticFeedback.mediumImpact();
          break;
        case 'heavy':
          HapticFeedback.heavyImpact();
          break;
        default:
          HapticFeedback.lightImpact();
      }

      return BridgeResponse.success(true);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }

  /*
   * 获取安全区域信息
   */
  Future<BridgeResponse> _safeArea() async {
    try {
      final context = Appbridgenew().mainContext;
      if (context == null) {
        return BridgeResponse.error(
            -1, '没有可用于 UI 操作的有效 BuildContext。');
      }
      final padding = MediaQuery.of(context).padding;
      final safeArea = {
        'top': padding.top,
        'bottom': padding.bottom,
        'left': padding.left,
        'right': padding.right
      };
      return BridgeResponse.success(safeArea);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }
}