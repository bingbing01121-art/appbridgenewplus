/// 该文件定义了 AppBridge 所有模块的抽象基类 [BaseModule]。
/// 作为所有具体模块的父类，它强制模块实现处理方法调用 (`handleMethod`)
/// 和声明其支持的动作 (`getAvailableActions`) 的通用接口。
/// 它还提供了一个 `emitEvent` 函数，允许模块向 AppBridge 发送事件。
library;

import 'package:flutter/widgets.dart';
import '../models/bridge_response.dart';

/*
 * 基础模块抽象类
 */
abstract class BaseModule {
  // 具体模块可以使用的 EmitEvent 函数
  late Function(String event, dynamic payload) emitEvent;

  /*
   * 设置 emitEvent 函数的方法
   */
  void setEmitEvent(Function(String event, dynamic payload) func) {
    emitEvent = func;
  }

  /*
   * 处理模块方法调用
   */
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]);

  /*
   * 获取模块支持的所有动作列表
   */
  List<String> getAvailableActions();
}
