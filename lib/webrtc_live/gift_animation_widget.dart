/// 该文件定义了礼物动画 Widget [GiftAnimationWidget]。
/// 此 Widget 负责在直播或视频播放界面显示用户赠送的礼物动画，
/// 例如显示一个飞行的火箭图标和赠送文本。
/// 它使用 Flutter 的动画系统实现复杂的组合动画效果（移动、渐隐、缩放），
/// 并在动画完成后通过回调通知父组件进行清理。
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';

/*
 * 礼物动画 Widget
 */
class GiftAnimationWidget extends StatefulWidget {
  // 用户名
  final String user;
  // 礼物
  final String gift;
  // 动画完成回调
  final VoidCallback onComplete;

  /*
   * GiftAnimationWidget 构造函数
   */
  const GiftAnimationWidget({
    required Key key,
    required this.user,
    required this.gift,
    required this.onComplete,
  }) : super(key: key);

  @override
  State<GiftAnimationWidget> createState() => _GiftAnimationWidgetState();
}

/*
 * 礼物动画 Widget 的状态管理
 */
class _GiftAnimationWidgetState extends State<GiftAnimationWidget>
    with SingleTickerProviderStateMixin {
  // 动画控制器
  late AnimationController _controller;
  // 垂直移动动画
  late Animation<double> _moveAnimation;
  // 渐入渐出动画
  late Animation<double> _fadeAnimation;
  // 缩放动画
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 3000),
      vsync: this,
    );

    _moveAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeIn,
    );

    _fadeAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 10),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 70),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 20),
    ]).animate(_controller);

    _scaleAnimation = Tween<double>(begin: 1.2, end: 0.5).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.linear,
      ),
    );

    _controller.forward();

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete();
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
    final screenHeight = MediaQuery.of(context).size.height;

    return AnimatedBuilder(
      animation: _moveAnimation,
      builder: (context, child) {
        final topOffset = Tween<double>(begin: screenHeight - 150, end: -200)
            .evaluate(_moveAnimation);

        return Positioned(
          top: topOffset,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: child,
          ),
        );
      },
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 火箭图标
              Transform.rotate(
                angle: -math.pi / 4,
                child: const Icon(
                  Icons.rocket_launch,
                  color: Colors.deepOrange,
                  size: 100,
                  shadows: [
                    Shadow(
                        blurRadius: 15.0,
                        color: Colors.deepOrangeAccent,
                        offset: Offset(0, 0))
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // 文本标签
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${widget.user} 送出了 火箭 🚀',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    shadows: [
                      Shadow(
                          blurRadius: 5.0,
                          color: Colors.black,
                          offset: Offset(1, 1))
                    ],
                  ),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}
