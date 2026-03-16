/// 该文件实现了直播间弹幕（子弹幕）显示的核心组件。
/// 它包括了弹幕消息的数据模型 [DanmakuMessage]、
/// 管理和渲染所有弹幕的叠加层 Widget [DanmakuOverlay]，
/// 以及单个弹幕从屏幕一侧滚动到另一侧的动画逻辑 [_DanmakuItem]。
/// 弹幕通过泳道管理机制确保不重叠。
library;
import 'dart:math';
import 'package:flutter/material.dart';

/*
 * 弹幕消息模型
 */
@immutable
class DanmakuMessage {
  // 消息 ID
  final String id;
  // 消息内容
  final String content;
  // 发送者
  final String sender;
  // 是否来自主播
  final bool isFromBroadcaster;
  // 是否为系统消息
  final bool isSystem;

  /*
   * DanmakuMessage 构造函数
   */
  const DanmakuMessage({
    required this.id,
    required this.content,
    required this.sender,
    this.isFromBroadcaster = false,
    this.isSystem = false,
  });

  @override
  // 运算符 ==
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DanmakuMessage &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  // 哈希码
  int get hashCode => id.hashCode;
}

/*
 * 弹幕叠加层 Widget
 */
class DanmakuOverlay extends StatefulWidget {
  /*
   * DanmakuOverlay 构造函数
   */
  const DanmakuOverlay({super.key});

  @override
  // 创建状态
  DanmakuOverlayState createState() => DanmakuOverlayState();
}

/*
 * 弹幕叠加层状态管理
 */
class DanmakuOverlayState extends State<DanmakuOverlay> {
  // 弹幕消息列表
  final List<DanmakuMessage> _danmakus = [];
  // 随机数生成器
  final Random _random = Random();
  // 可用弹幕泳道
  final List<int> _availableLanes =
      List.generate(10, (index) => index);
  // 泳道状态
  final Map<int, DanmakuMessage> _laneStatus = {};

  /*
   * 添加弹幕
   */
  void addDanmaku(DanmakuMessage message) {
    final DanmakuMessage messageWithId = message.id.isEmpty
        ? DanmakuMessage(
            id: '${DateTime.now().millisecondsSinceEpoch}-${_random.nextInt(9999)}',
            content: message.content,
            sender: message.sender,
            isFromBroadcaster: message.isFromBroadcaster,
          )
        : message;

    if (mounted) {
      setState(() {
        _danmakus.add(messageWithId);
      });
    }
  }

  /*
   * 清除所有弹幕
   */
  void clearDanmakus() {
    if (mounted) {
      setState(() {
        _danmakus.clear();
        _laneStatus.clear();
        _availableLanes.clear();
        _availableLanes.addAll(List.generate(10, (index) => index));
      });
    }
  }

  /*
   * 动画完成回调
   */
  void _onAnimationComplete(DanmakuMessage message) {
    if (mounted) {
      setState(() {
        _danmakus.remove(message);
        final lane = _laneStatus.entries
            .firstWhere((entry) => entry.value == message,
                orElse: () => const MapEntry(
                    -1, DanmakuMessage(id: '', content: '', sender: '')))
            .key;
        if (lane != -1) {
          _availableLanes.add(lane);
          _laneStatus.remove(lane);
        }
      });
    }
  }

  @override
  // 构建方法
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        for (final danmaku
            in _danmakus.where((d) => !_laneStatus.containsValue(d))) {
          if (_availableLanes.isNotEmpty) {
            final laneIndex = _availableLanes
                .removeAt(_random.nextInt(_availableLanes.length));
            _laneStatus[laneIndex] = danmaku;
          }
        }

        return Stack(
          children: _laneStatus.entries.map((entry) {
            final int laneIndex = entry.key;
            final DanmakuMessage danmaku = entry.value;

            return _DanmakuItem(
              key: ValueKey(danmaku.id),
              message: danmaku,
              totalLanes: _availableLanes.length + _laneStatus.length,
              laneIndex: laneIndex,
              onComplete: () => _onAnimationComplete(danmaku),
              constraints: constraints,
            );
          }).toList(),
        );
      },
    );
  }
}

/*
 * 单个弹幕项 Widget
 */
class _DanmakuItem extends StatefulWidget {
  // 弹幕消息
  final DanmakuMessage message;

  // 动画完成回调
  final VoidCallback onComplete;

  // 总泳道数
  final int totalLanes;

  // 泳道索引
  final int laneIndex;

  // 约束
  final BoxConstraints constraints;

  /*
   * _DanmakuItem 构造函数
   */
  const _DanmakuItem({
    super.key,
    required this.message,
    required this.onComplete,
    required this.totalLanes,
    required this.laneIndex,
    required this.constraints,
  });

  @override
  // 创建状态
  _DanmakuItemState createState() => _DanmakuItemState();
}

/*
 * 单个弹幕项的状态管理
 */
class _DanmakuItemState extends State<_DanmakuItem>
    with SingleTickerProviderStateMixin {
  // 动画控制器
  late AnimationController _controller;

  // 动画
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();

    final duration = Duration(seconds: Random().nextInt(5) + 8);

    _controller = AnimationController(duration: duration, vsync: this);

    _animation = Tween<double>(begin: 1.0, end: -1.0).animate(_controller)
      ..addListener(() {
        setState(() {});
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onComplete();
        }
      });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 根据泳道确定垂直位置
    final laneHeight = widget.constraints.maxHeight / widget.totalLanes;

    final top = widget.laneIndex * laneHeight;

    final screenWidth = widget.constraints.maxWidth;

    final position = _animation.value * screenWidth;
    const contentStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.bold,
      color: Colors.white,
      shadows: [
        Shadow(
          offset: Offset(1.0, 1.0),
          blurRadius: 2.0,
          color: Color.fromARGB(150, 0, 0, 0),
        ),
      ],
    );

    return Positioned(
      top: top,
      right: position,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
        decoration: BoxDecoration(
          color: Colors.blue.withOpacity(0.3),

          borderRadius: BorderRadius.circular(20.0),
        ),
        child: RichText(
          text: TextSpan(
            children: [
              TextSpan(text: widget.message.content, style: contentStyle),
            ],
          ),
        ),
      ),
    );
  }
}
