/// 该文件定义了一个应用范围的事件服务 [EventService]，
/// 采用单例模式设计，主要用于广播和监听应用内的各种事件，
/// 尤其是在此上下文中，它被用于日志记录和通知功能。
library;

import 'dart:async';

/*
 * 一个用于广播和监听应用范围事件的单例服务，
 * 在此上下文中专门用于日志记录。
 */
class EventService {
  // 单例模式的私有构造函数。
  EventService._internal();

  // 服务的单个实例。
  static final EventService _instance = EventService._internal();

  /*
   * 返回单例实例的工厂构造函数。
   */
  factory EventService() => _instance;

  // 一个广播 StreamController，允许多个监听器监听日志消息。
  final StreamController<String> _logController =
      StreamController<String>.broadcast();

  // 小部件可以收听新日志消息的公共流。
  Stream<String> get logStream => _logController.stream;

  /*
   * 向流中添加新的日志消息。
   * 
   * 应用程序的任何部分都可以调用此方法来广播日志。
   */
  void addLog(String log) {
    _logController.add(log);
  }

  /*
   * 在不再需要时关闭流控制器。
   * 
   * 应在处置应用程序时调用此方法以防止内存泄漏。
   */
  void dispose() {
    _logController.close();
  }
}
