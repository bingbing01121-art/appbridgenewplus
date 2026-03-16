# appbridgenewplus

A new Flutter plugin project.

## Getting Started

This project is a starting point for a Flutter
[plug-in package](https://flutter.dev/developing-packages/),
a specialized package that includes platform-specific implementation code for
Android and/or iOS.

For help getting started with Flutter development, view the
[online documentation](https://flutter.dev/docs), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## SDK 初始化流程

本节详细介绍了 AppBridge SDK 的初始化方式以及 H5 页面与 Flutter 应用程序之间如何建立通信。

### 1. Flutter `AppBridgeWebView` Widget 初始化

当在 Flutter 应用程序中创建并显示 `AppBridgeWebView` widget 时：
-   `AppBridgeWebView` 的 `initState` 方法被调用。
-   `assets/app_bridge.js` JavaScript 文件被加载到内存中。该脚本包含用于 H5 页面的 `window.AppBridge` 接口。
-   配置一个 `WebViewController`，启用 WebView 中的 JavaScript 执行。
-   注册一个名为 `AppBridgeChannel` 的关键 `JavaScriptChannel`。该通道充当 H5 (JavaScript) 向 Flutter (Dart) 端发送消息（方法调用）的桥梁。在此处接收到的消息由 `_handleAppBridgeMessage` 函数处理。
-   `AppBridgeH5接口.md` 文档中定义的所有 `module.method` 处理程序（例如 `core.getVersion`、`app.getStatus`）都与其各自的 Dart 实现注册。

### 2. JavaScript 接口 (`window.AppBridge`) 注入

WebView 成功加载网页后：
-   已加载的 `assets/app_bridge.js` 内容被注入到 WebView 的 JavaScript 上下文。
-   此注入脚本定义了全局 `window.AppBridge` 对象，使所有指定的 AppBridge 方法可用于 H5 页面（例如 `window.AppBridge.core.getVersion()`）。
-   每个 `window.AppBridge` 方法内部都会调用一个 `_callNative()` 辅助函数，用于准备发送给 Flutter 端的消息。

### 3. H5 到 Flutter 通信（方法调用）

当 H5 页面调用 `AppBridge` 方法（例如 `window.AppBridge.core.getVersion()`）时：
-   注入的 JavaScript 中的 `_callNative()` 函数会生成一个唯一的 `callId` 并创建一个 JavaScript `Promise`。它存储与该 `callId` 关联的 Promise 的 `resolve` 和 `reject` 函数。
-   方法详细信息（模块、方法名、参数和 `callId`）被序列化为 JSON 字符串。
-   然后，此 JSON 字符串通过 `window.AppBridgeChannel.postMessage()` 发送到 Flutter 应用程序。

### 4. Flutter 处理和响应

收到来自 H5 端的消​​息后：
-   Flutter 应用程序的 `_handleAppBridgeMessage` 函数处理传入的 JSON 字符串。
-   它反序列化 JSON 以提取 `callId`、模块、方法和参数。
-   执行相应的 Dart 处理函数（例如，`core.getVersion` 的 `_handleGetVersion`）。
-   Dart 函数的结果（包含 `code`、`data` 和 `msg` 的 `AppBridgeResponse`）随后与原始 `callId` 一起序列化。
-   此响应 JSON 通过在 WebView 的 JavaScript 上下文中执行 `window.AppBridge._handleResponse(responseJson)` 发送回 H5 页面。

### 5. H5 Promise 解析

回到 H5 页面：
-   `window.AppBridge._handleResponse` 函数接收来自 Flutter 的响应 JSON。
-   它解析 JSON，检索 `callId`，并使用它来查找原始 JavaScript `Promise` 的已存储的 `resolve` 或 `reject` 函数。
-   根据 `AppBridgeResponse` 中的 `code` 值（0 表示成功，非零表示错误），`Promise` 将被解析（带有 `data`）或拒绝（带有 `code` 和 `msg`），从而完成 H5 端的异步操作。



商业应用级别效果的通用设计建议：

1. 排版：
* 在整个应用程序中使用一致的字体家族。Google Fonts
  是现代、易读字体的绝佳资源（例如，Roboto、Lato、Poppins）。
* 为标题、正文和说明文字定义清晰的排版比例。
* 确保文本和背景之间有足够的对比度，以提高可读性。

2. 调色板：
* 超越基本蓝色。选择一个主要品牌色、一个次要强调色，以及一个用于背景、文
  本和边框的中性色调色板。
* 利用所选颜色的深浅和色调来创造深度。
* 考虑使用调色板生成器（例如，Coolors.co、Material Design
  颜色工具）来获取灵感。

3. 图标：
* 确保所有图标都来自一个统一的图标集（例如，Material Icons、Cupertino
  Icons，如果集成则使用 Font Awesome）。
* 保持一致的线条粗细和样式（实心与描边）。

4. 动画和过渡：
* 使用微妙的动画来实现状态变化（例如，按钮按下、浮层出现/消失、列表项添
  加），使 UI 感觉生动活泼且响应迅速。
* Curves.easeOut、Duration(milliseconds: 300) 是许多动画的良好起点。

5. 间距和布局：
* 保持元素周围一致的内边距和外边距。如果可能，遵循网格系统。
* 使用 Card 小部件或具有清晰分隔的自定义容器将密集信息分解为逻辑部分。

6. 品牌化：
* 在适当的地方（例如，顶部浮层中的小徽标、自定义加载指示器）巧妙地融入您
  的应用程序的徽标或品牌元素。

视觉参考（概念性想法）：

对于主播和观众屏幕，请参考 Twitch、YouTube Live、TikTok Live 或 Bilibili
Live 等流行的直播平台。

主播屏幕：
* 顶部浮层：
    * 左侧：退出按钮（X），后跟“LIVE”徽章和直播标题。
    * 右侧：观众人数、分享/邀请按钮，以及一个“更多选项”（...）按钮（可
      dẫn 到设置、日志、观众管理）。
    * 示例：https://i.imgur.com/example_broadcaster_top.png
      (概念图，想象 Twitch 的顶部栏)
* 底部浮层（控制）：
    * 一排圆形
      IconButton，用于麦克风切换、摄像头切换、切换摄像头，以及可能的一个
      “特效/滤镜”按钮。
    * 这些按钮可以具有磨砂玻璃（模糊）背景效果。
    * 示例：https://i.imgur.com/example_broadcaster_bottom_controls.png
      (概念图，类似 TikTok 的底部控制)
* 聊天输入/管理：
    * 聊天输入字段位于最底部，类似于您现在拥有的，但可能具有略微抬高、圆
      角的 Container。
    * 观众列表管理可以是一个单独的
      BottomSheet，带有头像、名称和审核操作（禁言、踢出）。
    * 示例：https://i.imgur.com/example_chat_input.png
      (概念图，类似一个精致的移动聊天输入)

观众屏幕：
* 顶部浮层：
    * 左侧：返回按钮、主播的小头像/头像、主播名称。
    * 右侧：关注按钮、分享按钮、观众人数。
    * 示例：https://i.imgur.com/example_viewer_top.png (概念图，想象
      YouTube Live 的顶部栏)
* 聊天浮层（在视频上）：
    * 半透明的消息气泡从左下方出现，向上滚动。
    * 主播消息、系统消息和普通观众消息使用不同的颜色。
    * 示例：https://i.imgur.com/example_chat_overlay.png (概念图，类似
      Twitch 聊天浮层)
* 底部互动栏：
    * 聊天输入 TextField（左对齐）
    * IconButton，用于点赞（浮动的心形动画！）、礼物（打开礼物选择
      BottomSheet）、分享。
    * 示例：https://i.imgur.com/example_viewer_bottom_interaction.png
      (概念图，类似 TikTok 的底部互动栏)
* 房间列表（直播前）：
    * 每个房间的卡片可以显示一个小缩略图/预览、主播的头像和名称、当前观
      众人数以及一个清晰的“加入”按钮。
    * 示例：https://i.imgur.com/example_room_list.png
      (概念图，类似直播应用程序的发现页面)

  ---
这总结了主播和观众模块的详细 UI 分析和初步优化。我专注于重构 UI
元素，使其更灵活和现代化，并为进一步的视觉美化提供了概念性指导。