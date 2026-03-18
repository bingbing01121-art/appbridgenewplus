/// 该文件定义了心形动画 Widget [HeartAnimationWidget]。
/// 此 Widget 负责在直播或视频播放界面显示用户点赞或发送的“心形”效果，
/// 通过组合 Flutter 的动画（缩放、渐隐、滑动），
/// 呈现一个从屏幕底部指定位置升起并逐渐消失的心形动画。
/// 动画完成后通过回调通知父组件进行清理。
library;

import 'package:flutter/material.dart';

/*
 * 心形动画 Widget
 */
class HeartAnimationWidget extends StatefulWidget {
  // 动画完成回调
  final VoidCallback onComplete;

  /*
   * HeartAnimationWidget 构造函数
   */
  const HeartAnimationWidget({required Key key, required this.onComplete})
      : super(key: key);

  @override
  // 创建状态
  State<HeartAnimationWidget> createState() => _HeartAnimationWidgetState();
}

/*
 * 心形动画 Widget 的状态管理
 */
class _HeartAnimationWidgetState extends State<HeartAnimationWidget>
    with SingleTickerProviderStateMixin {
  // 动画控制器
  late AnimationController _controller;
  // 缩放动画
  late Animation<double> _scaleAnimation;
  // 渐变动画
  late Animation<double> _fadeAnimation;
  // 滑动动画
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.5).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOut,
      ),
    );

    _fadeAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.5, 1.0, curve: Curves.easeIn),
      ),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.0, 0.0),
      end: const Offset(0.0, 0.0),
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOut,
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
    return Positioned(
      right: 10.0,
      bottom: 280.0,
      child: SlideTransition(
        position: _slideAnimation,
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: const Icon(
              Icons.favorite,
              color: Colors.red,
              size: 60,
            ),
          ),
        ),
      ),
    );
  }
}
