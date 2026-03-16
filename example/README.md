# appbridgenew_example

Demonstrates how to use the appbridgenew plugin.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

0305-------

1. APP 退出：iOS 端点击“退出”现已支持 exit(0) 强制退出。
2. LiveActivity：为相关方法提供了空实现，消除了 H5 调用时的报错。
3. 直播息屏：直播期间已强制开启屏幕常亮。
4. 后台直播：配置了UIBackgroundModes，支持锁屏或切后台后继续维持直播连接。
5. 延迟/缓存优化：为主播端设置了1000kbps码率限制，为观众端设置了800kbps限制及2秒播放缓冲延迟，显著降低了服务器压力并提升了播放稳定性。
