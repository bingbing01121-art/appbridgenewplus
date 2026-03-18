/// 该文件定义了 AppBridge 中常用的公共类型定义。
/// 目前主要定义了 `EmitEvent` 类型，用于抽象事件触发的函数签名，
/// 确保 AppBridge 内部各模块之间事件传递的一致性。
library;

import 'dart:async';

typedef EmitEvent = Future<void> Function(String event, dynamic payload);
