/// 该文件实现了视频播放器页面 [VideoPlayerPage]。
/// 它提供了视频播放、进度控制、音量/亮度调节、全屏切换、画中画模式、
/// 弹幕显示、收藏、M3U8 视频缓存管理、视频质量切换以及字幕选择等丰富功能。
/// 页面通过 `Appbridgenew` 实例与 H5 或原生应用进行事件交互。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:appbridgenewplus/appbridgenewplus.dart';
import 'package:appbridgenewplus/appbridgenewplus_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

// 定义常量
const _kProgressUpdateInterval = Duration(milliseconds: 500);

/*
 * 视频播放器页面
 */
class VideoPlayerPage extends StatefulWidget {
  // 视频 ID
  final String videoId;
  // 视频播放 URL
  final String videoUrl;
  // 视频标题
  final String? title;
  // 字幕 URL
  final String? subtitleUrl;
  // 预览图 VTT URL
  final String? vttUrl;
  // 是否显示缓存状态
  final bool showCachingInfo;
  // Bridge 交互实例
  final Appbridgenew? appBridge;

  /*
   * VideoPlayerPage 构造函数
   */
  const VideoPlayerPage({
    super.key,
    required this.videoId,
    required this.videoUrl,
    this.title,
    this.subtitleUrl,
    this.vttUrl,
    this.appBridge,
    this.showCachingInfo = true,
  });

  @override
  // 创建状态
  _VideoPlayerPageState createState() => _VideoPlayerPageState();
}

/*
 * 视频播放器页面的状态管理
 */
class _VideoPlayerPageState extends State<VideoPlayerPage>
    with SingleTickerProviderStateMixin {
  late VideoPlayerController _videoPlayerController;
  final Completer<void> _playerInitializedCompleter = Completer<void>();
  late WebViewController _logWebViewController;
  String? _logViewerHtml;
  Duration _lastPosition = Duration.zero;

  // 是否播放中
  bool _isPlaying = false;
  // 是否缓冲中
  bool _isBuffering = false;
  // 播放速度
  double _currentPlaybackSpeed = 1.0;
  // 是否全屏模式
  bool _isFullscreen = false;

  // 底部控制栏显示状态
  bool _controlsVisible = true;
  // 自动隐藏计时器
  Timer? _controlsHideTimer;
  // 进度刷新定时器
  Timer? _progressUpdateTimer;
  // 弹幕处理定时器
  Timer? _commentTimer;

  // 日志缓存
  final List<String> _pendingLogMessages = [];
  // 日志 WebView 是否准备就绪
  bool _isLogWebViewReady = false;

  // 垂直起始
  Offset? _dragStart;
  // 水平起始
  Offset? _horizontalDragStart;
  // 开始跳转位置
  Duration _initialSeekPosition = Duration.zero;
  // 目标位置
  Duration _dragSeekPosition = Duration.zero;
  // 是否正在水平快进
  bool _isSeeking = false;
  // 开始亮度
  double _initialBrightness = 0.5;
  // 开始音量
  double _initialVolume = 0.5;
  // 实时亮度
  double _currentBrightness = 0.5;

  // 是否显示中间的调节框
  bool _isAdjusting = false;
  // 'volume', 'brightness', 'seek'
  String _adjustType = '';
  // 提示框自动隐藏
  Timer? _adjustIndicatorHideTimer;

  // 操作进度条时的锁定标志
  bool _isDraggingScrubBar = false;
  // 是否在进度条擦洗
  bool _isScrubbing = false;
  // 当前预览时间
  Duration _scrubbingPosition = Duration.zero;
  // 预览图横向位置
  double _currentScrubThumbnailOffset = 0.0;
  // VTT 数据
  List<VttThumbnail> _thumbnails = [];
  // 当前匹配的关键帧
  VttThumbnail? _currentPreviewThumbnail;

  // 画中画模式
  bool _isPiPMode = false;
  // 收藏状态
  bool _isFavorite = false;
  // 弹幕
  final List<DanmakuComment> _comments = [];
  // 弹幕计数器
  int _commentCounter = 0;

  // 是否已缓存
  bool _isCached = false;
  // 是否正在缓存
  bool _isCaching = false;
  // 缓存进度
  int _cachingProgress = 0;
  // 缓存速度
  String _cachingSpeed = '';
  // 已缓存字节数
  int _cachingBytesDownloaded = 0;
  // 总缓存字节数
  int _cachingBytesTotal = 0;
  // m3u8 进度订阅
  StreamSubscription? _m3u8ProgressSubscription;
  // 画中画模式订阅
  StreamSubscription? _pipModeSubscription;
  // 视频状态订阅
  StreamSubscription? _videoStateSubscription;

  @override
  void initState() {
    super.initState();

    _initializePlayer();
    _initVolumeAndBrightness();
    _loadVttData();

    _m3u8ProgressSubscription =
        Appbridgenew().onM3u8DownloadProgressStream.listen((args) {
      if (!mounted) return;

      final eventId = args['id'] as String?;
      final videoHashId = sha1.convert(utf8.encode(widget.videoUrl)).toString();
      if (eventId != videoHashId) {
        return;
      }

      setState(() {
        _isCaching = (args['status'] == "downloading");
        _cachingProgress = args['progress'] ?? 0;
        _cachingSpeed = args['speed'] ?? '0 KB/s';
        _cachingBytesDownloaded =
            (args['bytesDownloaded'] as num?)?.toInt() ?? 0;
        _cachingBytesTotal = (args['bytesTotal'] as num?)?.toInt() ?? 0;
        if (args['status'] == "completed") {
          _isCached = true;
        }
      });
    });

    _pipModeSubscription = Appbridgenew().onPiPModeChangedStream.listen((args) {
      if (!mounted) return;
      final bool isInPiP = args['isInPictureInPictureMode'] ?? false;

      setState(() {
        _isPiPMode = isInPiP;
        if (!_isPiPMode) {
          _isFullscreen = false;
        } else {
          _controlsHideTimer?.cancel();
          _controlsVisible = false;
        }
      });

      if (!isInPiP) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
      }
      _log('PiP模式切换: ${isInPiP ? "进入" : "退出"}');
    });

    _videoStateSubscription =
        Appbridgenew().onVideoStateChangedStream.listen((args) {
      if (!mounted) return;
      final String state = args['state'];
      _log('原生视频事件: $state');
      if (state == 'player.muted' || state == 'player.unmuted') {
        _emit(state, args);
      }
    });

    _logWebViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (url) {
        if (mounted) {
          setState(() => _isLogWebViewReady = true);
          for (final msg in _pendingLogMessages) {
            _log(msg);
          }
          _pendingLogMessages.clear();
        }
      }));
    _loadLogViewerHtml();
  }

  /*
   * 加载关键帧预览 VTT 文件
   */
  Future<void> _loadVttData() async {
    final String url = widget.vttUrl ??
        "https://artplayer.org/assets/sample/bbb-thumbnails.vtt";
    try {
      final dio = Dio();
      final response = await dio.get(url);
      if (!mounted) return;
      if (response.statusCode == 200) {
        final baseUrl = url.substring(0, url.lastIndexOf('/') + 1);
        _parseVtt(response.data.toString(), baseUrl);
      }
    } catch (e) {
      debugPrint('关键帧 VTT 加载失败: $e');
    }
  }

  /*
   * 解析 VTT
   */
  void _parseVtt(String content, String baseUrl) {
    final List<VttThumbnail> temp = [];
    final lines = content.split('\n');
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].contains('-->')) {
        final times = lines[i].split('-->');
        if (i + 1 < lines.length) {
          temp.add(VttThumbnail.parse(
            _parseVttTime(times[0].trim()),
            _parseVttTime(times[1].trim()),
            lines[i + 1].trim(),
            baseUrl,
          ));
        }
      }
    }
    if (mounted) setState(() => _thumbnails = temp);
  }

  /*
   * 解析 VTT 时间
   */
  Duration _parseVttTime(String time) {
    final parts = time.split(':');
    final secondsParts = parts.last.split('.');
    return Duration(
      hours: parts.length == 3 ? int.parse(parts[0]) : 0,
      minutes: parts.length == 3 ? int.parse(parts[1]) : int.parse(parts[0]),
      seconds: int.parse(secondsParts[0]),
      milliseconds: int.parse(secondsParts[1]),
    );
  }

  /*
   * 日志记录逻辑
   */
  void _log(String message) {
    if (_isLogWebViewReady && mounted) {
      _logWebViewController
          .runJavaScript('addLog(`${message.replaceAll('`', '\\`')}`)');
    } else {
      _pendingLogMessages.add(message);
    }
  }

  /*
   * 加载日志查看器 HTML
   */
  Future<void> _loadLogViewerHtml() async {
    final html = await DefaultAssetBundle.of(context)
        .loadString('packages/appbridgenewplus/assets/video_log_viewer.html');
    if (mounted) {
      setState(() {
        _logViewerHtml = html;
        _logWebViewController.loadHtmlString(_logViewerHtml!);
      });
    }
  }

  /*
   * 初始化音量和亮度
   */
  void _initVolumeAndBrightness() async {
    try {
      _currentBrightness = await ScreenBrightness().current;
    } catch (_) {}
  }

  /*
   * 下发桥接事件并记录中文日志详情
   */
  void _emit(String eventName, [Map<String, dynamic> data = const {}]) {
    final payload = {
      'videoId': widget.videoUrl,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      ...data
    };
    widget.appBridge?.emitEvent(eventName, payload);
    _log('事件下发: $eventName, 详情: $payload');
  }

  /*
   * 播放器初始化
   */
  Future<void> _initializePlayer() async {
    try {
      final Map<String, dynamic> cacheStatus = await AppbridgenewPlatform
          .instance
          .checkM3u8CacheStatus(url: widget.videoUrl);
      if (mounted) setState(() => _isCached = cacheStatus['isCached'] ?? false);

      _videoPlayerController =
          VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
      await _videoPlayerController.initialize();
      _setupListenersAndPlay();
      if (!_playerInitializedCompleter.isCompleted) {
        _playerInitializedCompleter.complete();
      }

      final videoHashId = sha1.convert(utf8.encode(widget.videoUrl)).toString();
      AppbridgenewPlatform.instance.downloadM3u8(
        id: videoHashId,
        url: widget.videoUrl,
        duration: _videoPlayerController.value.duration.inSeconds,
      );
    } catch (e) {
      if (!mounted) return;
      if (!_playerInitializedCompleter.isCompleted) {
        _playerInitializedCompleter.completeError(e);
      }
    }
  }

  /*
   * 设置监听器并播放
   */
  void _setupListenersAndPlay() {
    if (!mounted) return;
    _startProgressTimer();
    _videoPlayerController.addListener(_unifiedListener);
    _videoPlayerController.addListener(_seekListener);
    _emit('player.ready',
        {'duration': _videoPlayerController.value.duration.inMilliseconds});
    _videoPlayerController.play();
  }

  /*
   * 统一监听器
   */
  void _unifiedListener() {
    if (!mounted) return;
    final value = _videoPlayerController.value;
    if (value.isPlaying != _isPlaying) {
      setState(() => _isPlaying = value.isPlaying);
      _emit(_isPlaying ? 'player.play' : 'player.pause',
          {'position': value.position.inMilliseconds});
    }
    if (value.isBuffering != _isBuffering) {
      setState(() => _isBuffering = value.isBuffering);
      _emit(_isBuffering ? 'player.buffering' : 'player.buffered');
    }
    if (value.isCompleted) _emit('player.ended');
  }

  /*
   * 查找监听器
   */
  void _seekListener() {
    if (!mounted) return;
    final value = _videoPlayerController.value;
    if (!_isScrubbing &&
        !_isSeeking &&
        (value.position - _lastPosition).abs().inMilliseconds > 1500) {
      _emit('player.seek', {'position': value.position.inMilliseconds});
    }
    _lastPosition = value.position;
  }

  /*
   * 启动进度定时器
   */
  void _startProgressTimer() {
    _progressUpdateTimer = Timer.periodic(_kProgressUpdateInterval, (timer) {
      if (mounted &&
          _videoPlayerController.value.isInitialized &&
          !_isSeeking &&
          !_isScrubbing) setState(() {});
    });
  }

  /*
   * 切换播放/暂停
   */
  void _togglePlayPause() {
    setState(() {
      _isPlaying
          ? _videoPlayerController.pause()
          : _videoPlayerController.play();
    });
  }

  /*
   * 切换全屏
   */
  void _toggleFullscreen() {
    setState(() {
      _isFullscreen = !_isFullscreen;
      if (_isFullscreen) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight
        ]);
        _emit('player.fullscreen.enter');
      } else {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        SystemChrome.setPreferredOrientations(
            [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
        _emit('player.fullscreen.exit');
      }
    });
  }

  @override
  void dispose() {
    _emit('player.stop');
    if (_playerInitializedCompleter.isCompleted) {
      _videoPlayerController.dispose();
    }
    _commentTimer?.cancel();
    _progressUpdateTimer?.cancel();
    _adjustIndicatorHideTimer?.cancel();
    _m3u8ProgressSubscription?.cancel();
    _pipModeSubscription?.cancel();
    _videoStateSubscription?.cancel();
    super.dispose();
  }

  /*
   * 垂直拖动开始
   */
  void _onVerticalDragStart(DragStartDetails details) {
    _controlsHideTimer?.cancel();
    _dragStart = details.globalPosition;
    _initialBrightness = _currentBrightness;
    _initialVolume = _videoPlayerController.value.volume;
  }

  /*
   * 水平拖动开始
   */
  void _onHorizontalDragStart(DragStartDetails details) {
    if (_isDraggingScrubBar || _isScrubbing) return;
    if (details.globalPosition.dy >
        (MediaQuery.of(context).size.height - 120)) {
      return;
    }

    _controlsHideTimer?.cancel();
    _horizontalDragStart = details.globalPosition;
    _initialSeekPosition = _videoPlayerController.value.position;
    _isSeeking = true;
  }

  /*
   * 垂直拖动更新
   */
  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_dragStart == null || !mounted || _isSeeking) return;
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final deltaY = details.globalPosition.dy - _dragStart!.dy;

    if (details.globalPosition.dx < screenWidth / 2) {
      // 调亮度
      final newBrightness =
          (_initialBrightness - deltaY / screenHeight).clamp(0.0, 1.0);
      ScreenBrightness().setScreenBrightness(newBrightness);
      setState(() {
        _currentBrightness = newBrightness;
        _isAdjusting = true;
        _adjustType = 'brightness';
      });
    } else {
      // 调音量
      final oldVol = _videoPlayerController.value.volume;
      final newVolume =
          (_initialVolume - deltaY / screenHeight).clamp(0.0, 1.0);
      _videoPlayerController.setVolume(newVolume);
      if (oldVol > 0 && newVolume == 0) {
        _emit('player.muted', {'volume': 0.0});
      } else if (oldVol == 0 && newVolume > 0) {
        _emit('player.unmuted', {'volume': newVolume});
      }
      setState(() {
        _isAdjusting = true;
        _adjustType = 'volume';
      });
    }
    _resetAdjustIndicatorTimer();
  }

  /*
   * 水平拖动更新
   */
  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (_horizontalDragStart == null || !mounted || _isDraggingScrubBar) return;
    final deltaX = details.globalPosition.dx - _horizontalDragStart!.dx;
    final int seekSeconds =
        (deltaX / MediaQuery.of(context).size.width * 60).toInt();
    Duration newPos = _initialSeekPosition + Duration(seconds: seekSeconds);
    if (newPos < Duration.zero) {
      newPos = Duration.zero;
    } else if (newPos > _videoPlayerController.value.duration) {
      newPos = _videoPlayerController.value.duration;
    }
    _dragSeekPosition = newPos;
    setState(() {
      _isAdjusting = true;
      _adjustType = 'seek';
    });
  }

  /*
   * 垂直拖动结束
   */
  void _onVerticalDragEnd(DragEndDetails details) {
    _dragStart = null;
    _startControlsHideTimer();
  }

  /*
   * 水平拖动结束
   */
  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_isSeeking) {
      _videoPlayerController.seekTo(_dragSeekPosition);
      _emit('player.seek', {'position': _dragSeekPosition.inMilliseconds});
      _isSeeking = false;
    }
    _horizontalDragStart = null;
    setState(() => _isAdjusting = false);
    _startControlsHideTimer();
  }

  /*
   * 重置调节指示器定时器
   */
  void _resetAdjustIndicatorTimer() {
    _adjustIndicatorHideTimer?.cancel();
    _adjustIndicatorHideTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => _isAdjusting = false);
    });
  }

  /*
   * 进度条拖动开始
   */
  void _onScrubBarDragStart(DragStartDetails details, double scrubBarWidth) {
    if (!_videoPlayerController.value.isInitialized) return;
    _controlsHideTimer?.cancel();
    setState(() {
      _isDraggingScrubBar = true;
      _isScrubbing = true;
      _currentScrubThumbnailOffset = details.localPosition.dx;
    });
  }

  /*
   * 进度条拖动更新
   */
  void _onScrubBarDragUpdate(DragUpdateDetails details, double scrubBarWidth) {
    if (!_videoPlayerController.value.isInitialized || !_isScrubbing) return;
    final percentage =
        (details.localPosition.dx / scrubBarWidth).clamp(0.0, 1.0);
    final pos = Duration(
        milliseconds:
            (_videoPlayerController.value.duration.inMilliseconds * percentage)
                .round());
    VttThumbnail? match;
    try {
      match = _thumbnails.firstWhere((t) => pos >= t.start && pos <= t.end);
    } catch (_) {}
    setState(() {
      _scrubbingPosition = pos;
      _currentScrubThumbnailOffset = details.localPosition.dx;
      _currentPreviewThumbnail = match;
    });
  }

  /*
   * 进度条拖动结束
   */
  void _onScrubBarDragEnd(DragEndDetails details) {
    _videoPlayerController.seekTo(_scrubbingPosition);
    _emit('player.seek', {'position': _scrubbingPosition.inMilliseconds});
    setState(() {
      _isScrubbing = false;
      _isDraggingScrubBar = false;
      _currentPreviewThumbnail = null;
    });
    _startControlsHideTimer();
  }

  /*
   * 进度条拖动重置
   */
  void _onScrubBarDragReset() {
    setState(() {
      _isScrubbing = false;
      _isDraggingScrubBar = false;
    });
    _startControlsHideTimer();
  }

  /*
   * 切换收藏状态
   */
  void _toggleFavorite() {
    setState(() => _isFavorite = !_isFavorite);
    _emit(_isFavorite ? 'player.fav.add' : 'player.fav.remove');
  }

  /*
   * 切换静音状态
   */
  void _toggleMute() {
    final bool isMuting = _videoPlayerController.value.volume > 0;
    final double newVol = isMuting ? 0.0 : 1.0;
    _videoPlayerController.setVolume(newVol);
    _emit(isMuting ? 'player.muted' : 'player.unmuted', {'volume': newVol});
    setState(() {});
  }

  /*
   * 添加评论
   */
  void _addComment() {
    if (!_videoPlayerController.value.isInitialized) return;
    final msg = '${_videoPlayerController.value.position.inSeconds}秒弹幕';
    setState(() {
      _comments.add(DanmakuComment(id: _commentCounter++, text: msg));
    });
    _emit('player.comment.new', {'text': msg});
  }

  /*
   * 切换视频清晰度
   */
  void _changeQuality(String quality) async {
    _log('切换清晰度至: $quality');
    final currentPos = _videoPlayerController.value.position;
    final wasPlaying = _isPlaying;
    await _videoPlayerController.pause();
    await _videoPlayerController.dispose();
    _videoPlayerController =
        VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
    await _videoPlayerController.initialize();
    await _videoPlayerController.seekTo(currentPos);
    if (wasPlaying) _videoPlayerController.play();
    setState(() {});
    _emit('player.quality.change', {'quality': quality});
  }

  /*
   * 显示播放速度选择弹窗
   */
  void _showPlaybackSpeedSheet() {
    showModalBottomSheet(
        context: context,
        builder: (context) => SafeArea(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [0.5, 1.0, 1.5, 2.0]
                    .map((s) => ListTile(
                        title: Text('${s}x'),
                        selected: _currentPlaybackSpeed == s,
                        onTap: () {
                          setState(() {
                            _currentPlaybackSpeed = s;
                            _videoPlayerController.setPlaybackSpeed(s);
                          });
                          _emit('player.rate.change', {'rate': s});
                          Navigator.pop(context);
                        }))
                    .toList())));
  }

  /*
   * 显示清晰度选择弹窗
   */
  void _showQualitySheet() {
    showModalBottomSheet(
        context: context,
        builder: (context) => SafeArea(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                children: ['1080p', '720p', '480p']
                    .map((q) => ListTile(
                        title: Text(q),
                        onTap: () {
                          _changeQuality(q);
                          Navigator.pop(context);
                        }))
                    .toList())));
  }

  /*
   * 显示字幕选择弹窗
   */
  void _showSubtitleSheet() {
    const String defaultVtt =
        "https://artplayer.org/assets/sample/subtitle.vtt";
    showModalBottomSheet(
        context: context,
        builder: (context) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  title: const Text('关闭字幕'),
                  onTap: () {
                    _videoPlayerController.setClosedCaptionFile(null);
                    _emit('player.subtitle.change', {'lang': 'off'});
                    Navigator.pop(context);
                  }),
              ListTile(
                  title: const Text('中文 (WebVTT)'),
                  onTap: () {
                    _emit('player.subtitle.change', {
                      'lang': 'zh',
                      'url': widget.subtitleUrl ?? defaultVtt
                    });
                    Navigator.pop(context);
                  })
            ])));
  }

  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery.of(context).orientation;
    bool shouldBeFullscreen = _isFullscreen;

    if (orientation == Orientation.portrait) {
      shouldBeFullscreen = false;
    }

    // 渲染播放区域
    final videoPlayerArea = FutureBuilder<void>(
      future: _playerInitializedCompleter.future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          return AspectRatio(
              aspectRatio: _videoPlayerController.value.aspectRatio,
              child: GestureDetector(
                onVerticalDragStart: _onVerticalDragStart,
                onVerticalDragUpdate: _onVerticalDragUpdate,
                onVerticalDragEnd: _onVerticalDragEnd,
                onHorizontalDragStart: _onHorizontalDragStart,
                onHorizontalDragUpdate: _onHorizontalDragUpdate,
                onHorizontalDragEnd: _onHorizontalDragEnd,
                onTap: _toggleControlsVisibility,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    VideoPlayer(_videoPlayerController),

                    // 浮动缩略图预览
                    if (_isScrubbing && _currentPreviewThumbnail != null)
                      Positioned(
                          bottom: 80,
                          left: _currentScrubThumbnailOffset.clamp(80.0,
                                  MediaQuery.of(context).size.width - 80.0) -
                              80,
                          child: Container(
                              width: 160,
                              height: 90,
                              decoration: BoxDecoration(
                                  border:
                                      Border.all(color: Colors.white, width: 2),
                                  color: Colors.black),
                              child: _buildThumbnailImage(
                                  _currentPreviewThumbnail!))),

                    // 右上角缓存标签
                    if (widget.showCachingInfo && !_isPiPMode)
                      Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8.0, vertical: 4.0),
                              decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(8.0)),
                              child: Text(
                                _isCaching
                                    ? (_cachingBytesTotal != -1
                                        ? '下载中: $_cachingProgress% ${(_cachingBytesTotal > 0 && _cachingBytesDownloaded > 0) ? '(${_formatBytes(_cachingBytesDownloaded)} / ${_formatBytes(_cachingBytesTotal)}) ' : ''}($_cachingSpeed)'
                                        : '下载中: $_cachingProgress% ($_cachingSpeed)')
                                    : (_isCached ? '已缓存' : '未缓存'),
                                style: const TextStyle(
                                    color: Colors.yellow, fontSize: 12),
                              ))),

                    // 中间反馈框
                    if (_isAdjusting && !_isPiPMode)
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(10)),
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(
                                _adjustType == 'brightness'
                                    ? Icons.brightness_6
                                    : (_adjustType == 'volume'
                                        ? Icons.volume_up
                                        : Icons.fast_forward),
                                color: Colors.white,
                                size: 36),
                            const SizedBox(height: 8),
                            Text(
                                _adjustType == 'seek'
                                    ? _formatDuration(_dragSeekPosition)
                                    : '${(_videoPlayerController.value.volume * 100).toInt()}%',
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 14))
                          ])),

                    // 底部控制栏
                    Align(
                        alignment: Alignment.bottomCenter,
                        child: AnimatedOpacity(
                            opacity: _controlsVisible ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 300),
                            child: AbsorbPointer(
                                absorbing: !_controlsVisible,
                                child: GestureDetector(
                                    onTap: () => _startControlsHideTimer(),
                                    onHorizontalDragStart: (_) {},
                                    onVerticalDragStart: (_) {},
                                    child: _buildVideoControls())))),

                    // 底部 2 像素进度线
                    if (!_controlsVisible && !_isPiPMode)
                      Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: SizedBox(
                              height: 2,
                              child: LinearProgressIndicator(
                                  value: _videoPlayerController
                                              .value.duration.inMilliseconds >
                                          0
                                      ? _videoPlayerController
                                              .value.position.inMilliseconds /
                                          _videoPlayerController
                                              .value.duration.inMilliseconds
                                      : 0,
                                  backgroundColor: Colors.transparent,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                          Colors.blue)))),

                    // 平滑弹幕
                    ..._comments.map((comment) => DanmakuWidget(
                        key: ValueKey(comment.id),
                        comment: comment,
                        onComplete: (id) => setState(
                            () => _comments.removeWhere((c) => c.id == id)))),
                  ],
                ),
              ));
        } else {
          return const AspectRatio(
              aspectRatio: 16 / 9,
              child: Center(child: CircularProgressIndicator()));
        }
      },
    );

    if (shouldBeFullscreen || _isPiPMode) {
      return Scaffold(
          backgroundColor: Colors.black, body: Center(child: videoPlayerArea));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? '视频播放器演示'),
        actions: [
          IconButton(
              icon: Icon(_isFavorite ? Icons.star : Icons.star_border,
                  color: Colors.blue),
              onPressed: _toggleFavorite)
        ],
      ),
      body: Column(children: <Widget>[
        videoPlayerArea,
        Expanded(child: Container() // Temporarily disable WebView for logging
            )
      ]),
    );
  }

  /*
   * 构建缩略图图片
   */
  Widget _buildThumbnailImage(VttThumbnail thumb) {
    if (thumb.rect == null) {
      return Image.network(thumb.imageUrl, fit: BoxFit.cover);
    }
    return ClipRect(
        child: OverflowBox(
            alignment: Alignment.topLeft,
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: Transform.translate(
                offset: Offset(-thumb.rect!.left, -thumb.rect!.top),
                child: Image.network(thumb.imageUrl, fit: BoxFit.none))));
  }

  /*
   * 构建视频控制器
   */
  Widget _buildVideoControls() {
    final currentPosition = _isScrubbing
        ? _scrubbingPosition
        : _videoPlayerController.value.position;
    final totalDuration = _videoPlayerController.value.duration;
    return Container(
      color: Colors.black54,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10.0),
              child: LayoutBuilder(builder: (context, constraints) {
                return Listener(
                  onPointerDown: (_) => _isDraggingScrubBar = true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (d) =>
                        _onScrubBarDragStart(d, constraints.maxWidth),
                    onHorizontalDragUpdate: (d) =>
                        _onScrubBarDragUpdate(d, constraints.maxWidth),
                    onHorizontalDragEnd: _onScrubBarDragEnd,
                    child: Container(
                      color: Colors.transparent,
                      alignment: Alignment.center,
                      child: VideoProgressIndicator(_videoPlayerController,
                          allowScrubbing: false,
                          colors: VideoProgressColors(
                              playedColor: Colors.blue,
                              bufferedColor: Colors.blue.withOpacity(0.4),
                              backgroundColor: Colors.grey)),
                    ),
                  ),
                );
              })),
          Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 4.0, vertical: 4.0),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(children: [
                      IconButton(
                          icon: Icon(
                              _isPlaying ? Icons.pause : Icons.play_arrow,
                              color: Colors.white),
                          onPressed: _togglePlayPause),
                      Text(
                          '${_formatDuration(currentPosition)}/${_formatDuration(totalDuration)}',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12)),
                      IconButton(
                          icon: Icon(
                              _videoPlayerController.value.volume == 0
                                  ? Icons.volume_off
                                  : Icons.volume_up,
                              color: Colors.white,
                              size: 20),
                          onPressed: _toggleMute)
                    ]),
                    Row(children: [
                      TextButton(
                          onPressed: _addComment,
                          child: const Text('弹幕',
                              style: TextStyle(
                                  color: Colors.white, fontSize: 12))),
                      IconButton(
                          icon: Icon(
                              _isFullscreen
                                  ? Icons.fullscreen_exit
                                  : Icons.fullscreen,
                              color: Colors.white,
                              size: 20),
                          onPressed: _toggleFullscreen),
                      if (_isFullscreen)
                        IconButton(
                            icon: const Icon(Icons.picture_in_picture_alt,
                                color: Colors.white, size: 20),
                            onPressed: () {
                              AppbridgenewPlatform.instance
                                  .enterPipMode(widget.videoId);
                            }),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert,
                            color: Colors.white, size: 20),
                        onSelected: (val) {
                          if (val == 'speed') {
                            _showPlaybackSpeedSheet();
                          } else if (val == 'quality') {
                            _showQualitySheet();
                          } else if (val == 'subtitle') {
                            _showSubtitleSheet();
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                              value: 'speed', child: Text('播放倍速')),
                          const PopupMenuItem(
                              value: 'quality', child: Text('清晰度')),
                          const PopupMenuItem(
                              value: 'subtitle', child: Text('字幕')),
                        ],
                      )
                    ]),
                  ])),
        ],
      ),
    );
  }

  /*
   * 格式化时长
   */
  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /*
   * 格式化字节
   */
  String _formatBytes(int bytes, {int decimals = 1}) {
    if (bytes <= 0) return "0 B";
    const suffixes = ["B", "KB", "MB", "GB", "TB"];
    var i = (log(bytes) / log(1024)).floor();
    return '${(bytes / pow(1024, i)).toStringAsFixed(decimals)} ${suffixes[i]}';
  }

  /*
   * 切换控制器可见性
   */
  void _toggleControlsVisibility() {
    setState(() {
      _controlsVisible = !_controlsVisible;
      if (_controlsVisible) _startControlsHideTimer();
    });
  }

  /*
   * 启动控制器隐藏定时器
   */
  void _startControlsHideTimer() {
    _controlsHideTimer?.cancel();
    _controlsHideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _controlsVisible = false;
        });
      }
    });
  }
}

/*
 * VTT 缩略图
 */
class VttThumbnail {
  // 开始时间
  final Duration start;
  // 结束时间
  final Duration end;
  // 图片 URL
  final String imageUrl;
  // 矩形区域
  final Rect? rect;

  /*
   * VttThumbnail 构造函数
   */
  VttThumbnail(
      {required this.start,
      required this.end,
      required this.imageUrl,
      this.rect});

  /*
   * 从信息解析 VttThumbnail
   */
  factory VttThumbnail.parse(
      Duration start, Duration end, String info, String baseUrl) {
    if (info.contains('#xywh=')) {
      final parts = info.split('#xywh=');
      final imageUrl =
          parts[0].startsWith('http') ? parts[0] : baseUrl + parts[0];
      final coords = parts[1].split(',').map((e) => double.parse(e)).toList();
      return VttThumbnail(
          start: start,
          end: end,
          imageUrl: imageUrl,
          rect: Rect.fromLTWH(coords[0], coords[1], coords[2], coords[3]));
    }
    return VttThumbnail(
        start: start,
        end: end,
        imageUrl: info.startsWith('http') ? info : baseUrl + info);
  }
}

/*
 * 弹幕评论
 */
class DanmakuComment {
  // ID
  final int id;
  // 文本
  final String text;

  /*
   * DanmakuComment 构造函数
   */
  DanmakuComment({required this.id, required this.text});
}

/*
 * 弹幕 Widget
 */
class DanmakuWidget extends StatefulWidget {
  // 评论
  final DanmakuComment comment;
  // 完成回调
  final Function(int) onComplete;

  /*
   * DanmakuWidget 构造函数
   */
  const DanmakuWidget(
      {super.key, required this.comment, required this.onComplete});

  @override
  // 创建状态
  _DanmakuWidgetState createState() => _DanmakuWidgetState();
}

/*
 * 弹幕 Widget 的状态管理
 */
class _DanmakuWidgetState extends State<DanmakuWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _animation;
  late double _randomTop;

  @override
  void initState() {
    super.initState();
    _randomTop = (Random().nextInt(8) * 35.0) + 20.0;
    _controller =
        AnimationController(duration: const Duration(seconds: 8), vsync: this);
    _animation = Tween<Offset>(
            begin: const Offset(1.2, 0), end: const Offset(-1.2, 0))
        .animate(CurvedAnimation(parent: _controller, curve: Curves.linear));
    _controller.forward().then((_) {
      if (mounted) widget.onComplete(widget.comment.id);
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
        top: _randomTop,
        left: 0,
        right: 0,
        child: SlideTransition(
            position: _animation,
            child: UnconstrainedBox(
                child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.75),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(
                              color: Colors.black26,
                              blurRadius: 4,
                              offset: Offset(2, 2))
                        ]),
                    child: Text(widget.comment.text,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold))))));
  }
}
