import 'dart:convert';
import 'package:appbridgenewplus/appbridgenew.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/*
 * AppBridgeWebView 是一个封装了 WebView 的 Flutter 小部件，
 * 它允许 Web 内容与 Flutter 应用之间通过 AppBridge 进行双向通信。
 */
class AppBridgeWebView extends StatefulWidget {
  /*
   * AppBridgeWebView 构造函数
   */
  const AppBridgeWebView({
    super.key,
    this.onWebViewCreated,
    this.initialUrl,
    this.onPageStarted,
    this.onPageFinished,
    this.onWebResourceError,
    this.gestureRecognizers,
    this.initialHtmlContent,
  });

  // WebView 创建完成后的回调函数
  final Function(WebViewController controller)?
      onWebViewCreated;
  
  // 初始加载的 URL
  final String? initialUrl;
  
  // 页面开始加载时的回调函数
  final Function(String url)? onPageStarted;

  // 页面加载完成时的回调函数
  final Function(String url)? onPageFinished;

  // 网页资源加载错误时的回调函数
  final Function(WebResourceError error)? onWebResourceError;

  // 手势识别器集合
  final Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers;

  // 初始加载的 HTML 内容
  final String? initialHtmlContent;

  @override
  // 创建状态
  State<AppBridgeWebView> createState() => _AppBridgeWebViewState();
}

/*
 * AppBridgeWebView 的状态管理类
 */
class _AppBridgeWebViewState extends State<AppBridgeWebView> {

  // WebView 控制器
  late final WebViewController _controller;

  // 从 assets 加载的 AppBridge JavaScript 代码
  String _appBridgeJs = '';

  @override
  void initState() {
    super.initState();

    _loadAppBridgeJsAsset();

    const PlatformWebViewControllerCreationParams params = PlatformWebViewControllerCreationParams();

    final WebViewController controller =
        WebViewController.fromPlatformCreationParams(params);

    if (!kIsWeb) {
      controller
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0x00000000))
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (int progress) {
          
            },
            onPageStarted: widget.onPageStarted,
            onPageFinished: (String url) async {
              print('WebView: Page finished loading: $url');
              if (_appBridgeJs.isNotEmpty) {
                print('WebView: Injecting _appBridgeJs...');
                await _controller.runJavaScript(_appBridgeJs);
                print('WebView: Injected _appBridgeJs. Checking for triggerInitSDK...');
                final isSDKReady = await _controller
                    .runJavaScriptReturningResult("window.AppBridge && typeof window.AppBridge.triggerInitSDK === 'function'");
                print('WebView: isSDKReady check result: $isSDKReady');
                if (isSDKReady == true) {
                  print('WebView: Calling AppBridge.triggerInitSDK()...');
                  await _controller.runJavaScript("AppBridge.triggerInitSDK();");
                  print('WebView: AppBridge.triggerInitSDK() called.');
                } else {
                  print('WebView: AppBridge.triggerInitSDK is NOT ready or not found.');
                }
              } else {
                print('WebView: _appBridgeJs is empty, not injecting.');
              }
              if (widget.onPageFinished != null) {
                widget.onPageFinished!(url);
              }
            },
            onWebResourceError: widget.onWebResourceError,
            onNavigationRequest: (NavigationRequest request) {
              if (request.url.startsWith('https://www.youtube.com/')) {
            
                return NavigationDecision.prevent;
              }
          
              return NavigationDecision.navigate;
            },
          ),
        );
    }

    if (widget.onWebViewCreated != null) {
      widget.onWebViewCreated!(controller);
    }

    _controller = controller;
    Appbridgenew().registerWebViewController(_controller, context);
    _loadContent();
  }

  @override
  void dispose() {
    Appbridgenew().unregisterWebViewController(_controller);
    super.dispose();
  }

  /*
   * 从 assets 加载 app_bridge.js 文件
   */
  Future<void> _loadAppBridgeJsAsset() async {
    try {
      _appBridgeJs = await rootBundle.loadString('packages/appbridgenewplus/assets/app_bridge.js');
  
    } catch (e, stack) {
  
    }
  }

  @override
  Widget build(BuildContext context) {
    return WebViewWidget(
      controller: _controller,
      gestureRecognizers: widget.gestureRecognizers ??
          const <Factory<OneSequenceGestureRecognizer>>{},
    );
  }

  /*
   * 加载 WebView 的初始内容
   */
  Future<void> _loadContent() async {
    if (widget.initialHtmlContent != null) {
      await _controller.loadHtmlString(widget.initialHtmlContent!);
    } else if (widget.initialUrl != null) {
      if (widget.initialUrl!.startsWith('packages/') ||
          widget.initialUrl!.endsWith('.html')) {
        await _controller.loadFlutterAsset(widget.initialUrl!);
      } else {
        await _controller.loadRequest(Uri.parse(widget.initialUrl!));
      }
    } else {
  
      await _controller.loadRequest(Uri.parse('google.com'));
    }
  }
}
