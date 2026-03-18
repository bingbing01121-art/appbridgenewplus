/// 该文件定义了 WebRTC 相关的配置常量 [WebRTCConfig]。
/// 主要用于存储信令服务器的 URL，供 WebRTC 模块（主播和观众端）使用。
/// 开发者可以通过修改此文件来切换不同的信令服务器地址。
class WebRTCConfig {
  // 信令服务器 URL
  static const String signalingServerUrl = 'wss://live-test-stai.onrender.com';
  // static const String signalingServerUrl = 'ws://localhost:8088';
}
