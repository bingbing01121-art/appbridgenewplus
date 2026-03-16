/// 该文件实现了直播主播端的核心功能和 UI [BroadcasterScreen]。
/// 它负责管理本地视频流（摄像头和麦克风）、与信令服务器进行通信以处理观众连接、
/// 发送和接收 WebRTC SDP Offer/Answer 以及 ICE Candidate。
/// 此外，它还提供了直播前的房间管理（创建房间、设置密码）、直播中的控制（切换摄像头、麦克风静音）、
/// 观众管理（禁言、踢人）以及聊天和礼物动画等丰富的交互功能。
import 'dart:async';
import 'dart:math';
import 'package:appbridgenewplus/webrtc_live/danmaku_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:http/http.dart' as import_http;
import 'package:uuid/uuid.dart';
import 'dart:convert';
import 'dart:io';
import 'package:appbridgenewplus/appbridgenew.dart';
import 'package:appbridgenewplus/webrtc_live/webrtc_config.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'gift_animation_widget.dart';
import 'heart_animation_widget.dart';

/*
 * 观众模型
 */
class Viewer {
  // 观众 ID
  final String id;
  // 观众用户名
  final String username;
  // RTCPeerConnection 实例
  RTCPeerConnection? pc;
  // RTCDataChannel 实例
  RTCDataChannel? dc;
  // 是否静音
  bool isMuted = false;

  /*
   * Viewer 构造函数
   */
  Viewer({required this.id, required this.username});
}

/*
 * 主播屏幕
 */
class BroadcasterScreen extends StatefulWidget {
  /*
   * BroadcasterScreen 构造函数
   */
  const BroadcasterScreen({super.key});

  @override
  // 创建状态
  State<BroadcasterScreen> createState() => _BroadcasterScreenState();
}

/*
 * 主播屏幕的状态管理
 */
class _BroadcasterScreenState extends State<BroadcasterScreen>
    with WidgetsBindingObserver {
  // 本地渲染器
  final _localRenderer = RTCVideoRenderer();
  // AppBridge 插件
  final _appbridgenewPlugin = Appbridgenew();
  // 本地媒体流
  MediaStream? _localStream;
  // WebSocket 通道
  WebSocketChannel? _channel;
  // 观众列表
  final Map<String, Viewer> _viewers = {};
  // 是否正在直播
  bool _isStreaming = false;
  // 是否前置摄像头
  bool _isFrontCamera = true;
  // 摄像头是否开启
  bool _isCameraOn = true;
  // 可用摄像头列表
  List<MediaDeviceInfo> _cameras = [];
  // 是否显示弹幕
  bool _showDanmaku = true;

  // 信令服务器 URL
  final String _signalingServerUrl = WebRTCConfig.signalingServerUrl;
  // 日志列表
  List<String> _logs = [];
  // 弹幕叠加层键
  final GlobalKey<DanmakuOverlayState> _danmakuKey =
      GlobalKey<DanmakuOverlayState>();
  // 聊天输入控制器
  final TextEditingController _chatInputController = TextEditingController();
  // 聊天输入焦点节点
  final FocusNode _chatInputFocusNode = FocusNode();
  // 房间名输入控制器
  final TextEditingController _roomNameController = TextEditingController();
  // 密码输入控制器
  final TextEditingController _passwordController =
      TextEditingController();
  // 当前房间 ID
  String? _currentRoomId;
  // 用户名
  String _username = '主播';
  // 麦克风是否静音
  bool _isMicrophoneMuted = false;
  // 持久 ID
  String? _persistentId;
  // SharedPreferences 实例
  late SharedPreferences _prefs;
  // 聊天消息列表
  final List<Map<String, dynamic>> _chatMessages = [];

  // 是否隐藏密码明文
  bool _obscurePassword = true;

  // 重连尝试次数
  int _reconnectAttempt = 0;
  // 是否正在重连
  bool _isReconnecting = false;
  // 是否正在连接服务器
  bool _isConnecting = false;
  // 重连定时器
  Timer? _reconnectTimer;
  // 心跳定时器
  Timer? _heartbeatTimer;
  // 是否显示叠加层
  bool _showOverlay = true;
  // 动画组件列表
  final List<Widget> _animationWidgets = [];
  // 是否有意断开信令连接
  bool _isIntentionalSignalingDisconnect = false;
  // 是否可以发送聊天消息
  bool _canSendChatMessage = true;
  // 聊天冷却定时器
  Timer? _chatCooldownTimer;

  /*
   * 显示礼物动画
   */
  void _showGiftAnimation(String user, String gift) {
    final key = UniqueKey();
    Widget animationWidget;

    if (gift == '点赞 👍') {
      animationWidget = HeartAnimationWidget(
        key: key,
        onComplete: () {
          if (!mounted) return;
          setState(() {
            _animationWidgets.removeWhere((widget) => widget.key == key);
          });
        },
      );
      final currentHearts =
          _animationWidgets.whereType<HeartAnimationWidget>().toList();
      if (currentHearts.length >= 5) {
        _animationWidgets.remove(currentHearts.first);
      }
    } else {
      animationWidget = GiftAnimationWidget(
        key: key,
        user: user,
        gift: gift,
        onComplete: () {
          if (!mounted) return;
          setState(() {
            _animationWidgets.removeWhere((widget) => widget.key == key);
          });
        },
      );
    }

    if (!mounted) return;
    setState(() {
      _animationWidgets.add(animationWidget);
    });
  }
  @override
  void initState() {
    super.initState();
    _preWarmServer(); // 预热服务器
    WidgetsBinding.instance.addObserver(this);
    initRenderers().then((_) {
      _initBroadcasterPreferences();
      _initializeCamerasAndPermissions(); // 恢复进入即初始化
    });
    // 开启屏幕常亮
    _appbridgenewPlugin.initLiveStream("broadcaster", "");
  }

  /*
   * 预热服务器 (唤醒 Render 冷启动)
   */
  Future<void> _preWarmServer() async {
    try {
      final String httpUrl = _signalingServerUrl
          .replaceFirst('wss://', 'https://')
          .replaceFirst('ws://', 'http://') + '/ping';
      _log('🔥 正在预热服务器以唤醒冷启动: $httpUrl');
      // 发起一个简单的 GET 请求，不需要等待结果
      import_http
          .get(Uri.parse(httpUrl))
          .timeout(const Duration(seconds: 5))
          .then((_) {
        _log('✅ 服务器预热请求已发出');
      }).catchError((e) {
        _log('ℹ️ 服务器预热完成或请求失败 (预期中): $e');
      });
    } catch (e) {
      _log('❌ 预热逻辑错误: $e');
    }
  }

  @override
  void dispose() {
    // 1. 发送信令告知服务器房间已关闭 (带意图说明)
    if (_isStreaming && _currentRoomId != null) {
      _log('👋 页面销毁，发送 close-room 消息 (带意图说明)...');
      _sendMessage({
        'type': 'close-room',
        'payload': {
          'roomId': _currentRoomId,
          'isIntentional': true,
          'reason': 'page-disposed'
        }
      });
    }

    // 恢复自动息屏
    _appbridgenewPlugin.stopLiveStream(_currentRoomId ?? "broadcaster");
    _localRenderer.dispose();
    _localStream?.getTracks().forEach((track) => track.stop());
    _localStream?.dispose();
    _viewers.forEach((id, viewer) {
      viewer.pc?.close();
      viewer.dc?.close();
    });
    _channel?.sink.close();
    _roomNameController.dispose();
    _chatInputController.dispose();
    _chatInputFocusNode.dispose();
    _passwordController.dispose();
    _stopReconnectionTimer();
    _chatCooldownTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (!_isStreaming) return;

    switch (state) {
      case AppLifecycleState.resumed:
        _log('App 进入前台: 尝试恢复直播流');
        if (_localStream != null) {
          _localStream!.getAudioTracks().forEach((track) => track.enabled =
              !_isMicrophoneMuted);
          _localStream!.getVideoTracks().forEach(
              (track) => track.enabled = _isCameraOn);
        }
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _log('App 进入后台/非活动/隐藏状态: 暂停直播流');
        if (_localStream != null) {
          _localStream!
              .getAudioTracks()
              .forEach((track) => track.enabled = false);
          _localStream!
              .getVideoTracks()
              .forEach((track) => track.enabled = false);
        }
        break;
      case AppLifecycleState.detached:
        _log('App 被终止或脱离: 停止直播流');
        _stopStream();
        break;
    }
  }

  /*
   * 初始化主播偏好设置
   */
  Future<void> _initBroadcasterPreferences() async {
    _prefs = await SharedPreferences.getInstance();
    _persistentId = _prefs.getString('broadcaster_persistent_id');
    if (_persistentId == null || _persistentId!.isEmpty) {
      _persistentId = const Uuid().v4();
      await _prefs.setString('broadcaster_persistent_id', _persistentId!);
    }
    final savedUsername = _prefs.getString('broadcaster_username');
    if (savedUsername != null && savedUsername.isNotEmpty) {
      setState(() {
        _username = savedUsername;
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _promptForBroadcasterUsername();
      });
    }
  }

  /*
   * 提示输入主播用户名
   */
  Future<void> _promptForBroadcasterUsername() async {
    final String? name = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        String? inputName;
        return AlertDialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(15.0)),
          title: Text('请输入您的昵称',
              style: TextStyle(
                  color: Colors.blue.shade700, fontWeight: FontWeight.bold)),
          content: TextField(
            autofocus: true,
            onChanged: (value) {
              inputName = value;
            },
            decoration: InputDecoration(
              hintText: '昵称',
              hintStyle: TextStyle(color: Colors.grey[400]),
              filled: true,
              fillColor: Colors.blue.shade50,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10.0),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10.0),
                borderSide: BorderSide(color: Colors.blue.shade700, width: 2.0),
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              style:
                  TextButton.styleFrom(foregroundColor: Colors.blue.shade700),
              child: const Text('确定'),
              onPressed: () {
                Navigator.of(context).pop(inputName);
              },
            ),
          ],
        );
      },
    );

    setState(() {
      _username = name != null && name.isNotEmpty
          ? name
          : '主播${DateTime.now().millisecondsSinceEpoch % 1000}';
    });
    await _prefs.setString('broadcaster_username', _username);
  }

  /*
   * 记录日志
   */
  void _log(String message) {
    final now = DateTime.now().toLocal();
    final String timestamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    if (!mounted) return;
    setState(() {
      _logs.insert(0, '[$timestamp] $message');
      if (_logs.length >= 30) {
        _logs.removeLast();
      }
    });
  }

  /*
   * 初始化渲染器
   */
  Future<void> initRenderers() async {
    _log("正在初始化本地渲染器。");
    await _localRenderer.initialize();

    // 针对 iOS 优化音频设置
    if (WebRTC.platformIsMobile && Platform.isIOS) {
      _log("针对 iOS 配置音频 Session：开启扬声器模式。");
      Helper.setAppleAudioConfiguration(AppleAudioConfiguration(
        appleAudioCategory: AppleAudioCategory.playAndRecord,
        appleAudioCategoryOptions: {
          AppleAudioCategoryOption.defaultToSpeaker,
          AppleAudioCategoryOption.allowBluetooth,
        },
        appleAudioMode: AppleAudioMode.videoChat,
      ));
    }
  }

  Future<void> _initializeCamerasAndPermissions() async {
    _log('1. 准备进入初始化流程...');
    _showSnackBar('Step 1: 正在停止旧硬件...', isError: false);
    
    try {
      // 1. 快速清理旧流
      if (_localStream != null) {
        for (var track in _localStream!.getTracks()) {
          track.stop();
        }
        _localStream!.dispose();
        _localStream = null;
      }
      _localRenderer.srcObject = null;
      _log('2. 旧资源已强制释放');

      // 2. 重新初始化渲染器
      _showSnackBar('Step 2: 正在重置渲染引擎...', isError: false);
      await _localRenderer.initialize();
      _log('3. 渲染器引擎已就绪');

      // 3. 权限检查
      _showSnackBar('Step 3: 检查系统权限...', isError: false);
      bool hasPermission = await _checkAndRequestPermissions();
      if (!hasPermission) {
        _showSnackBar('❌ 摄像头/麦克风权限未获得');
        return;
      }

      // 4. 获取流
      _showSnackBar('Step 4: 正在拉取摄像头画面...', isError: false);
      _localStream = await _getMediaStream();
      
      // 5. 挂载流
      _localRenderer.srcObject = _localStream;
      _log('4. 流已成功挂载到渲染器');

      if (mounted) {
        setState(() {});
        _showSnackBar('✅ 硬件重启成功', isError: false);
      }
    } catch (e) {
      _log('❌ 重启过程致命错误: $e');
      _showSnackBar('硬件错误: $e', isError: true);
    }
  }

  /*
   * 连接信令服务器
   */
  void _connectToSignalingServer({bool isReconnect = false}) {
    if (_channel != null) {
      _channel!.sink.close();
    }
    _log(isReconnect
        ? '尝试重连到信令服务器: $_signalingServerUrl'
        : '连接到信令服务器: $_signalingServerUrl');
    _hideSnackBar();
    try {
      _channel = WebSocketChannel.connect(Uri.parse(_signalingServerUrl));
      _log('📡 WebSocket 连接尝试已发起...');
      _startHeartbeat(); // 开启心跳
      _channel?.stream.listen(
        (message) {
          _log('📩 收到原始信令消息: $message');
          _handleSignalingMessage(jsonDecode(message));
          if (mounted && _isReconnecting) {
            setState(() {
              _reconnectAttempt = 0;
              _isReconnecting = false;
            });
            _stopReconnectionTimer();
            _showSnackBar('✅ 信令服务器连接成功！');
            if (_isStreaming) {
              _log('信令重连成功，正在向所有观众重新发送 Offer...');
              _viewers.forEach((viewerId, viewer) {
                if (viewer.pc != null) {
                  _createAndSendOffer(viewerId, viewer.pc!);
                }
              });
            }
          }
        },
        onDone: () {
          _log('🔌 WebSocket 连接已关闭。');
          _handleSignalingDisconnect();
        },
        onError: (error) {
          _log('❌ WebSocket 连接错误: $error');
          _handleSignalingDisconnect(error);
        },
        cancelOnError: true,
      );
      if (!isReconnect) {
        _appbridgenewPlugin.emitEvent('live.ready', {});
      }

      // 等待连接就绪后再发送注册消息
      _channel?.ready.then((_) {
        _log('✅ WebSocket 连接已就绪，正在发送注册信息...');
        _sendMessage({
          'type': 'register',
          'payload': {
            'role': 'broadcaster',
            'username': _username,
            'persistentId': _persistentId
          }
        });
      }).catchError((e) {
        _log('❌ WebSocket 准备就绪时发生错误: $e');
      });

      if (mounted && !isReconnect) {
        _showSnackBar('服务器连接中...');
      }
    } catch (e) {
      _log('❌ 连接信令服务器失败 (catch): $e');
      _handleSignalingDisconnect(e);
    }
  }

  /*
   * 注册为主播
   */
  void _registerAsBroadcaster(String roomId) {
    _sendMessage({
      'type': 'register',
      'payload': {
        'role': 'broadcaster',
        'username': _username,
        'roomId': roomId,
        'persistentId': _persistentId
      }
    });
    setState(() {
      _isStreaming = true;
    });
  }

  /*
   * 发送消息
   */
  void _sendMessage(Map<String, dynamic> message) {
    if (_channel?.sink != null && _persistentId != null) {
      // 确保 payload 存在且类型正确
      if (!message.containsKey('payload') || message['payload'] == null) {
        message['payload'] = <String, dynamic>{};
      } else {
        // 如果 payload 已存在，将其转换为 Map<String, dynamic> 以支持混入 senderId
        message['payload'] = Map<String, dynamic>.from(message['payload'] as Map);
      }
      
      message['payload']['senderId'] = _persistentId;
      try {
        _channel!.sink.add(jsonEncode(message));
        _log('⬆️ 已发送消息: ${message['type']}');
      } catch (e) {
        _log('❌ 发送消息失败 "${message['type']}": $e');
      }
    } else {
      _log('⚠️ 无法发送消息 "${message['type']}"：连接未就绪。');
    }
  }

  /*
   * 处理信令消息
   */
  void _handleSignalingMessage(Map<String, dynamic> message) {
    _log('📩 收到信令消息: ${message['type']}');
    final payload = message['payload'];
    switch (message['type']) {
      case 'registered':
        _log('✍️  用户注册成功 (ID: ${payload['userId'].substring(0, 8)})');
        if (_isStreaming && _currentRoomId != null) {
          _sendMessage({
            'type': 'rejoin-room',
            'payload': {
              'roomId': _currentRoomId,
              'roomName': _roomNameController.text.trim(),
              'password': _passwordController.text
            }
          });
          _log('⏳ 正在重新加入房间 "${_roomNameController.text.trim()}"...');
        } else {
          _sendMessage({
            'type': 'create-room',
            'payload': {
              'roomName': _roomNameController.text.trim(),
              'password': _passwordController.text
            }
          });
          _log('⏳ 正在创建房间 "${_roomNameController.text.trim()}"...');
        }
        break;

      case 'room-rejoined':
        _currentRoomId = payload['roomId'];
        _log('🚪 房间重连成功');
        _appbridgenewPlugin.emitEvent('live.ready',
            {'roomId': _currentRoomId, 'roomName': payload['roomName']});
        
        _viewers.forEach((id, viewer) => viewer.pc?.close());
        _viewers.clear();

        if (mounted) {
          setState(() {
            _isStreaming = true;
            _isCameraOn = true;
            _isConnecting = false;
          });
          _showSnackBar('✅ 服务器连接成功', isError: false);
        }
        
        if (_localStream != null) {
          _localRenderer.srcObject = _localStream;
        } else {
          _getMediaStream().then((_) {
            if (mounted) setState(() => _localRenderer.srcObject = _localStream);
          });
        }
        break;

      case 'room-created':
        _currentRoomId = payload['roomId'];
        _log('🚪 房间创建成功');

        if (mounted) {
          setState(() {
            _isStreaming = true;
            _isCameraOn = true;
            _isConnecting = false;
          });
          _showSnackBar('✅ 服务器连接成功', isError: false);
        }

        // 核心加固：强制刷新渲染器
        Future.microtask(() async {
          if (_localStream != null) {
            _log('🚀 正在强制挂载视频流...');
            // 确保视频轨道是开启的
            for (var track in _localStream!.getVideoTracks()) {
              track.enabled = true;
            }
            
            // 先清空再重新赋值，触发底层重绘
            _localRenderer.srcObject = null;
            await Future.delayed(const Duration(milliseconds: 100));
            _localRenderer.srcObject = _localStream;
            if (mounted) setState(() {});
            _log('✅ 视频流已重新挂载');
          } else {
            await _initializeCamerasAndPermissions();
          }
        });
        break;
      case 'new-viewer':
        _log('✨ 收到新观众通知: ${payload['username']} (${payload['viewerId'].substring(0, 8)})');
        if (mounted) {
          setState(() {
            _chatMessages.add({
              'sender': payload['username'],
              'text': ' 加入了直播间',
              'isSystem': true,
            });
          });
        }
        _createPeerConnection(payload['viewerId'], payload['username']);
        break;
      case 'answer':
        _log('🤝 收到 Answer 消息。');
        _handleAnswer(payload);
        break;
      case 'candidate':
        _log('📍 收到 Candidate 消息。');
        _handleCandidate(payload);
        break;
      case 'viewer-disconnected':
      case 'viewer-left':
        _log('👋 live.audience.leave → 观众 ${payload['viewerId']} 已断开');
        _appbridgenewPlugin.emitEvent('live.audience.leave',
            {'viewerId': payload['viewerId'], 'roomId': _currentRoomId});
        _closePeerConnection(payload['viewerId']);
        break;
      case 'reconnect-offer':
        _log('收到重连 Offer 消息。');
        _handleReconnectOffer(payload);
        break;
      case 'live.anchor.mute':
        _log('🔇 收到服务器消息：您的麦克风已静音。');
        _appbridgenewPlugin.emitEvent('live.anchor.mute', {
          'anchorId': _persistentId,
          'isMuted': true,
          'roomId': _currentRoomId
        });
        setState(() {
          _isMicrophoneMuted = true;
        });
        break;
      case 'live.anchor.unmute':
        _log('🔊 收到服务器消息：您的麦克风已取消静音。');
        _appbridgenewPlugin.emitEvent('live.anchor.unmute', {
          'anchorId': _persistentId,
          'isMuted': false,
          'roomId': _currentRoomId
        });
        setState(() {
          _isMicrophoneMuted = false;
        });
        break;
      default:
        _log('⚠️ 未知信令消息类型: ${message['type']}');
    }
  }

  /*
   * 处理数据通道消息
   */
  void _handleDataChannelMessage(Map<String, dynamic> msg, Viewer viewer) {
    final payload = msg['payload'];
    final broadcastMessage = jsonEncode(msg);

    switch (msg['type']) {
      case 'live.chat.message':
        _log('💬 [${viewer.username}]: ${payload['text']}');
        _appbridgenewPlugin.emitEvent('live.chat.message', {
          'sender': viewer.username,
          'message': payload['text'],
          'roomId': _currentRoomId
        });

        if (mounted) {
          setState(() {
            _chatMessages.add({
              'sender': viewer.username,
              'text': payload['text'],
              'isBroadcaster': false,
            });
          });
        }
        _danmakuKey.currentState?.addDanmaku(DanmakuMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
          content: '${payload['text']}',
          sender: viewer.username,
        ));
        _viewers.values.forEach((otherViewer) {
          if (otherViewer.id != viewer.id &&
              otherViewer.dc != null &&
              otherViewer.dc!.state == RTCDataChannelState.RTCDataChannelOpen) {
            otherViewer.dc!.send(RTCDataChannelMessage(broadcastMessage));
          }
        });
        break;
      case 'live.like':
        _log('👍 收到点赞来自: ${viewer.username}');
        _appbridgenewPlugin.emitEvent(
            'live.like', {'sender': viewer.username, 'roomId': _currentRoomId});
        if (mounted) {
          setState(() {
            _chatMessages.add({
              'sender': viewer.username,
              'text': '点了一个赞 👍',
              'isSystem': true,
            });
          });
        }
        _danmakuKey.currentState?.addDanmaku(DanmakuMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
          content: '👍 ${viewer.username} 点了个赞！',
          sender: viewer.username,
          isSystem: true,
        ));
        _showGiftAnimation(
            viewer.username, '点赞 👍');
        _viewers.values.forEach((otherViewer) {
          if (otherViewer.id != viewer.id &&
              otherViewer.dc != null &&
              otherViewer.dc!.state == RTCDataChannelState.RTCDataChannelOpen) {
            otherViewer.dc!.send(RTCDataChannelMessage(broadcastMessage));
          }
        });
        break;
      case 'live.gift.send':
        _log('🎁 收到礼物 [${payload['giftId']}] 来自: ${viewer.username}');
        _appbridgenewPlugin.emitEvent('live.gift.receive', {
          'sender': viewer.username,
          'giftId': payload['giftId'],
          'count': payload['count'] ?? 1,
          'roomId': _currentRoomId
        });
        if (mounted) {
          setState(() {
            _chatMessages.add({
              'sender': viewer.username,
              'text': '送出了 火箭 🚀',
              'isSystem': true,
            });
          });
        }
        _danmakuKey.currentState?.addDanmaku(DanmakuMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
          content: '🎁 ${viewer.username} 送出了 ${payload['giftId']}！',
          sender: viewer.username,
          isSystem: true,
        ));
        _showGiftAnimation(
            viewer.username, '火箭 🚀');
        _viewers.values.forEach((otherViewer) {
          if (otherViewer.id != viewer.id &&
              otherViewer.dc != null &&
              otherViewer.dc!.state == RTCDataChannelState.RTCDataChannelOpen) {
            otherViewer.dc!.send(RTCDataChannelMessage(broadcastMessage));
          }
        });
        break;
    }
  }

  /*
   * 创建 PeerConnection
   */
  Future<void> _createPeerConnection(String viewerId, String username) async {
    _log('✨ 为新观众 "$username" 创建 PeerConnection...');
    _appbridgenewPlugin.emitEvent('live.audience.join',
        {'viewerId': viewerId, 'username': username, 'roomId': _currentRoomId});

    final viewer = Viewer(id: viewerId, username: username);
    _viewers[viewerId] = viewer;

    final configuration = <String, dynamic>{
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
      ]
    };
    final pc = await createPeerConnection(configuration, {});
    viewer.pc = pc;
    _log('✅ PeerConnection for viewer ${username} created.');

    pc.onConnectionState = (state) {
      _log('🔄 与观众 "$username" 的连接状态: $state');
      _appbridgenewPlugin.emitEvent('live.connection.change', {
        'type': 'peerConnectionState',
        'state': state.toString(),
        'viewerId': username,
        'roomId': _currentRoomId
      });
    };
    pc.onIceConnectionState = (state) {
      _log('📡 ICE 连接状态 ($username): $state');
      _appbridgenewPlugin.emitEvent('live.connection.change', {
        'type': 'iceConnectionState',
        'state': state.toString(),
        'viewerId': username,
        'roomId': _currentRoomId
      });
    };
    pc.onIceCandidate = (candidate) {
      _log('⬆️ 为观众 "$username" 发送 ICE Candidate...');
      _sendMessage({
        'type': 'candidate',
        'payload': {'targetId': viewerId, 'candidate': candidate.toMap()}
      });
    };

    _localStream?.getTracks().forEach((track) {
      pc.addTrack(track, _localStream!);
      _log('Track added to PeerConnection for viewer $username: ${track.kind}');
    });

    final dcInit = RTCDataChannelInit();
    final dc = await pc.createDataChannel('chat', dcInit);
    viewer.dc = dc;
    _log('💬 DataChannel for viewer ${username} created.');

    dc.onDataChannelState = (state) {
      _log('💬 与观众 "$username" 的数据通道状态: $state');
      _appbridgenewPlugin.emitEvent('live.connection.change', {
        'type': 'dataChannelState',
        'state': state.toString(),
        'viewerId': username,
        'roomId': _currentRoomId
      });
    };
    dc.onMessage = (data) {
      _log('✉️ 收到数据通道消息 (viewer $username): ${data.text}');
      _handleDataChannelMessage(jsonDecode(data.text), viewer);
    };

    await _createAndSendOffer(viewerId, pc);
    setState(() {});
  }

  /*
   * 处理 Answer
   */
  Future<void> _handleAnswer(Map<String, dynamic> payload) async {
    final viewerId = payload['senderId'];
    final viewer = _viewers[viewerId];
    if (viewer?.pc != null) {
      _log('🤝 收到观众 "${viewer?.username}" 的 Answer');
      await viewer!.pc!.setRemoteDescription(RTCSessionDescription(
          payload['answer']['sdp'], payload['answer']['type']));
    }
  }

  /*
   * 处理 Candidate
   */
  Future<void> _handleCandidate(Map<String, dynamic> payload) async {
    final viewerId = payload['senderId'];
    final viewer = _viewers[viewerId];
    if (viewer?.pc != null) {
      _log('📍 收到观众 "${viewer?.username}" 的 ICE Candidate');
      await viewer!.pc!.addCandidate(RTCIceCandidate(
        payload['candidate']['candidate'],
        payload['candidate']['sdpMid'],
        payload['candidate']['sdpMLineIndex'],
      ));
    }
  }

  /*
   * 关闭 PeerConnection
   */
  void _closePeerConnection(String viewerId) {
    final viewer = _viewers[viewerId];
    if (viewer != null) {
      _log('关闭与观众 "$viewerId" 的 PeerConnection...');
      viewer.pc?.close();
      viewer.dc?.close();
      _viewers.remove(viewerId);
      setState(() {});
    }
  }

  /*
   * 处理重连 Offer
   */
  Future<void> _handleReconnectOffer(Map<String, dynamic> payload) async {
    final viewerId = payload['senderId'];
    final viewer = _viewers[viewerId];
    if (viewer?.pc != null) {
      _log('🤝 收到观众 "${viewer?.username}" 的重连 Offer');
      await viewer!.pc!.setRemoteDescription(RTCSessionDescription(
          payload['offer']['sdp'], payload['offer']['type']));
      var answer = await viewer.pc!.createAnswer();
      answer.sdp = _setCodecPreferences(answer.sdp!, 'VP8');
      await viewer.pc!.setLocalDescription(answer);
      _log('⬆️ 为观众 "$viewerId" 发送重连 Answer...');
      _sendMessage({
        'type': 'answer',
        'payload': {'targetId': viewerId, 'answer': answer.toMap()}
      });
    } else {
      _log('⚠️ 未找到观众 "$viewerId" 的 PeerConnection，无法处理重连 Offer。');
    }
  }

  /*
   * 创建并发送 Offer
   */
  Future<void> _createAndSendOffer(
      String viewerId, RTCPeerConnection pc) async {
    var offer = await pc.createOffer();
    offer.sdp = _setCodecPreferences(offer.sdp!, 'VP8');
    // 在 SDP 中注入码率限制 (b=AS:800 表示 800kbps)
    offer.sdp = _setBandwidthLimit(offer.sdp!, 800); 
    await pc.setLocalDescription(offer);
    _log('⬆️ 为观众 "$viewerId" 发送 Offer...');
    _sendMessage({
      'type': 'offer',
      'payload': {'targetId': viewerId, 'offer': offer.toMap()}
    });
  }

  /*
   * 设置编解码器偏好
   */
  String _setCodecPreferences(String sdp, String codec) {
    List<String> sdpLines = sdp.split('\r\n');
    List<String> mLines = [];
    String? mediaType;
    int? payloadTypeForCodec;
    for (int i = 0; i < sdpLines.length; i++) {
      String line = sdpLines[i];
      if (line.startsWith('m=video')) {
        mediaType = 'video';
      } else if (mediaType == 'video' && line.startsWith('a=rtpmap:')) {
        if (line.contains('$codec/90000')) {
          payloadTypeForCodec = int.tryParse(line.split(':')[1].split(' ')[0]);
          break;
        }
      }
    }
    if (payloadTypeForCodec != null) {
      for (int i = 0; i < sdpLines.length; i++) {
        String line = sdpLines[i];
        if (line.startsWith('m=video')) {
          List<String> parts = line.split(' ');
          parts.removeWhere(
              (element) => element == payloadTypeForCodec.toString());
          parts.insert(3, payloadTypeForCodec.toString());
          sdpLines[i] = parts.join(' ');
          break;
        }
      }
    }
    return sdpLines.join('\r\n');
  }

  /*
   * 在 SDP 中设置码率限制 (b=AS:xxx)
   */
  String _setBandwidthLimit(String sdp, int bitrateKbps) {
    // 兼容多种换行符
    List<String> lines = sdp.split(RegExp(r'\r?\n'));
    int mVideoIndex = -1;

    for (int i = 0; i < lines.length; i++) {
      if (lines[i].startsWith('m=video')) {
        mVideoIndex = i;
        break;
      }
    }

    if (mVideoIndex != -1) {
      // 在 m=video 之后插入 b=AS 和 b=TIAS 参数
      lines.insert(mVideoIndex + 1, 'b=AS:$bitrateKbps');
      lines.insert(mVideoIndex + 2, 'b=TIAS:${bitrateKbps * 1000}');
    }

    return lines.join('\r\n');
  }

  /*
   * 开始直播流
   */
  Future<void> _startStream() async {
    final roomName = _roomNameController.text.trim();
    if (roomName.isEmpty) {
      _log('⚠️ 请输入房间名!');
      return;
    }

    setState(() {
      _isConnecting = true;
    });

    _log('▶️ live.start → 准备开始直播...');

    // 如果因为某种原因流还是空的，尝试最后开启一次
    if (_localStream == null) {
      _log('⏳ 正在尝试开启摄像头流...');
      await _initializeCamerasAndPermissions();
    }

    if (_localStream == null) {
      _log('❌ 摄像头启动失败，无法推流。');
      _showSnackBar('无法获取摄像头，请检查权限或设备状态', isError: true);
      return;
    }

    _appbridgenewPlugin.emitEvent('live.start', {});

    _isIntentionalSignalingDisconnect = false;
    try {
      _connectToSignalingServer();
      _log('⏳ 连接信令服务器并注册...');
    } catch (e) {
      _log('❌ 启动直播失败: $e');
    }
  }

  /*
   * 检查并请求权限
   */
  Future<bool> _checkAndRequestPermissions() async {
    _log('正在检查直播所需权限 (iOS 优化版)...');
    
    // 1. 尝试请求权限。如果已授予，则不弹窗，直接返回状态
    PermissionStatus cameraStatus = await Permission.camera.request();
    PermissionStatus microphoneStatus = await Permission.microphone.request();

    bool granted = false;
    if (cameraStatus.isGranted && microphoneStatus.isGranted) {
      _log('✅ 摄像头和麦克风权限已确认授予');
      granted = true;
    } else {
      _log('❌ 权限未完全授予: Camera=$cameraStatus, Mic=$microphoneStatus');
      granted = false;
    }
    return granted;
  }

  /*
   * 获取媒体流
   */
  Future<MediaStream> _getMediaStream() async {
    _log('正在获取本地媒体流...');
    
    // 使用 iOS 最稳健的 640x480 强制约束
    final Map<String, dynamic> constraints = {
      'audio': true,
      'video': {
        'mandatory': {
          'minWidth': '640',
          'minHeight': '480',
          'minFrameRate': '30',
        },
        'facingMode': _isFrontCamera ? 'user' : 'environment',
        'optional': [],
      }
    };

    try {
      final stream = await navigator.mediaDevices.getUserMedia(constraints);
      // 激活所有轨道
      for (var track in stream.getTracks()) {
        track.enabled = true;
      }
      _log('✅ 已获得媒体流: ${stream.id}');
      return stream;
    } catch (e) {
      _log('⚠️ 理想配置失败 ($e)，尝试万能极简模式...');
      return await navigator.mediaDevices.getUserMedia({'audio': true, 'video': true});
    }
  }

  /*
   * 切换摄像头
   */
  void _toggleCamera() async {
    if (_localStream == null) return;
    final videoTrack = _localStream!.getVideoTracks().first;
    await videoTrack.switchCamera();
    setState(() {
      _isFrontCamera = !_isFrontCamera;
      _log('📸 切换摄像头到：${_isFrontCamera ? '前置' : '后置'}');
    });
  }

  /*
   * 切换摄像头开/关
   */
  void _toggleCameraOnOff() {
    if (_localStream == null) return;
    _isCameraOn = !_isCameraOn;
    _localStream!.getVideoTracks().forEach((track) {
      track.enabled = _isCameraOn;
    });
    _log('💡 摄像头已${_isCameraOn ? '开启' : '关闭'}');
    setState(() {});
  }

  /*
   * 切换麦克风
   */
  void _toggleMicrophone() {
    if (_localStream == null) {
      _log('⚠️ 尚未获取到本地媒体流!');
      return;
    }
    _isMicrophoneMuted = !_isMicrophoneMuted;
    _localStream!.getAudioTracks().forEach((track) {
      track.enabled = !_isMicrophoneMuted;
    });
    final messageType =
        _isMicrophoneMuted ? 'live.anchor.mute' : 'live.anchor.unmute';
    _log(
        '${_isMicrophoneMuted ? '🔇' : '🔊'} 您的麦克风已${_isMicrophoneMuted ? '静音' : '取消静音'}。');
    _appbridgenewPlugin.emitEvent(messageType, {
      'anchorId': _persistentId,
      'isMuted': _isMicrophoneMuted,
      'roomId': _currentRoomId
    });
    _sendMessage({
      'type': messageType,
      'payload': {'anchorId': '主播', 'isMuted': _isMicrophoneMuted}
    });
    setState(() {});
  }

  /*
   * 停止直播流
   */
  void _stopStream() {
    _log('⏹️ live.stop → 直播结束，正在关闭所有连接...');
    _appbridgenewPlugin.emitEvent('live.stop', {'roomId': _currentRoomId});
    _localStream?.getTracks().forEach((track) => track.stop());
    _localStream?.dispose();
    _localStream = null;
    _localRenderer.srcObject = null;
    _viewers.keys.toList().forEach(_closePeerConnection);
    if (_currentRoomId != null) {
      _sendMessage({
        'type': 'close-room',
        'payload': {'roomId': _currentRoomId}
      });
      _log('📤 向信令服务器发送关闭房间消息: $_currentRoomId');
    }
    _isIntentionalSignalingDisconnect = true;
    _channel?.sink.close();
    _stopReconnectionTimer();
    _currentRoomId = null;
    setState(() {
      _isStreaming = false;
      _isMicrophoneMuted = false;
    });
  }

  /*
   * 踢出用户
   */
  void _kickUser(String viewerId) {
    _log('👢 正在请求服务器将观众 ${viewerId} 踢出...');
    _sendMessage({
      'type': 'kick-user',
      'payload': {'targetId': viewerId}
    });
  }

  /*
   * 切换静音状态
   */
  void _toggleMute(String viewerId, StateSetter modalSetState) {
    final viewer = _viewers[viewerId];
    if (viewer == null ||
        viewer.dc == null ||
        viewer.dc!.state != RTCDataChannelState.RTCDataChannelOpen) {
      _log('❌ 数据通道未开启，无法发送禁言命令');
      return;
    }
    modalSetState(() {
      final viewer = _viewers[viewerId];
      if (viewer == null ||
          viewer.dc == null ||
          viewer.dc!.state != RTCDataChannelState.RTCDataChannelOpen) {
        _log('❌ 数据通道未开启，无法发送禁言命令');
        return;
      }
      viewer.isMuted = !viewer.isMuted;

      final action = viewer.isMuted ? 'mute-chat' : 'unmute-chat';
      _log('💬 正在向观众 "${viewer.username}" 发送 "$action" 命令...');
      viewer.dc!.send(RTCDataChannelMessage(jsonEncode({
        'type': 'moderation',
        'payload': {'action': action}
      })));
    });
  }

  /*
   * 发送聊天消息
   */
  void _sendChatMessage(String text) {
    if (text.isEmpty) return;
    if (!_canSendChatMessage) {
      _showSnackBar('发送消息过快，请稍候。', isError: true);
      return;
    }

    setState(() {
      _canSendChatMessage = false;
    });

    _chatCooldownTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _canSendChatMessage = true;
        });
      }
    });

    final message = {
      'type': 'live.chat.message',
      'payload': {'user': '主播', 'text': text}
    };
    final messageString = jsonEncode(message);
    _viewers.values.forEach((viewer) {
      if (viewer.dc != null &&
          viewer.dc!.state == RTCDataChannelState.RTCDataChannelOpen) {
        viewer.dc!.send(RTCDataChannelMessage(messageString));
      }
    });
    if (mounted) {
      setState(() {
        _chatMessages.add({
          'sender': '主播',
          'text': text,
          'isBroadcaster': true,
        });
      });
    }
    _danmakuKey.currentState?.addDanmaku(DanmakuMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
      content: '(我) $text',
      sender: '主播',
      isFromBroadcaster: true,
    ));
    _log('💬 (我): $text');
    _chatInputController.clear();
    _chatInputFocusNode.unfocus();
  }

  /*
   * 切换弹幕显示
   */
  void _toggleDanmaku() {
    setState(() {
      _showDanmaku = !_showDanmaku;
    });
  }

  /*
   * 显示退出确认对话框
   */
  Future<void> _showExitConfirmationDialog() async {
    if (!mounted) return;
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('确认退出'),
          content: const SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                Text('您确定要结束直播并退出吗？'),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('取消'),
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
            ),
            TextButton(
              child: const Text('结束直播'),
              onPressed: () {
                _log('👋 主播主动结束直播，发送 close-room 消息 (带意图说明)...');
                _sendMessage({
                  'type': 'close-room',
                  'payload': {
                    'roomId': _currentRoomId,
                    'isIntentional': true,
                    'reason': 'broadcaster-exit'
                  }
                });
                
                setState(() {
                  _isStreaming = false;
                });
                
                Navigator.of(dialogContext).pop();
                if (mounted) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        );
      },
    );
  }

  /*
   * 处理信令断开连接
   */
  void _handleSignalingDisconnect([dynamic error]) {
    _log('🛑 信令服务器连接断开或发生错误: ${error ?? "未知"}');
    _stopHeartbeat(); // 停止心跳
    _appbridgenewPlugin.emitEvent(
        'live.error', {'message': '信令服务器连接断开', 'details': error?.toString()});

    if (_isIntentionalSignalingDisconnect) {
      _log('信令连接被有意断开，不尝试重连。');
      setState(() {
        _isReconnecting = false;
        _reconnectAttempt = 0;
        _isIntentionalSignalingDisconnect = false;
      });
      return;
    }

    if (!mounted || _isReconnecting) {
      return;
    }

    setState(() {
      _isReconnecting = true;
    });

    _showSnackBar('信令服务器连接断开，尝试重连...', isError: true);
    _attemptReconnect();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: PopScope(
        canPop: false,
        onPopInvoked: (didPop) async {
          if (didPop) return;
          _showExitConfirmationDialog();
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          backgroundColor: Colors.blue, // 关键诊断色：如果是蓝色，说明视频没出来；如果是白色，说明布局被挡了
          body: Stack(
            fit: StackFit.expand,
            children: [
              // 1. 底层：视频渲染
              RTCVideoView(
                _localRenderer,
                key: ValueKey('vid_${_localStream?.id}_${_isStreaming}'),
                mirror: false, // 暂时禁用镜像，排查兼容性
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),

              // 永久调试层 (仅在推流中可见)
              /*if (_isStreaming)
                Positioned(
                  top: 100,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    color: Colors.red.withOpacity(0.7),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('流ID: ${_localStream?.id ?? "NULL"}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                        const SizedBox(height: 5),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ElevatedButton(
                              onPressed: () {
                                _log('🔘 手动触发流重挂载...');
                                setState(() {
                                  _localRenderer.srcObject = null;
                                  _localRenderer.srcObject = _localStream;
                                });
                              },
                              child: const Text('刷新渲染器'),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: () {
                                _log('🔘 手动触发硬件重启...');
                                _initializeCamerasAndPermissions();
                              },
                              child: const Text('完全重置硬件'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),*/

              // 2. 准备阶段：覆盖全屏的白色层
              if (!_isStreaming)
                Container(
                  color: Colors.white,
                  child: Stack(
                    children: [
                      _buildPreStreamControls(),
                      if (_isConnecting)
                        Container(
                          color: Colors.black54,
                          child: const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircularProgressIndicator(color: Colors.white),
                                SizedBox(height: 20),
                                Text('正在连接...', style: TextStyle(color: Colors.white)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

              // 3. 直播阶段：浮层（全透明）
              if (_isStreaming) _buildLiveUI(),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建直播中 UI 层
  Widget _buildLiveUI() {
    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        setState(() {
          _showOverlay = !_showOverlay;
        });
      },
      onDoubleTap: () {
        if (_isStreaming) {
          _showGiftAnimation(_username, '点赞 👍');
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ..._animationWidgets,
          if (_showDanmaku) DanmakuOverlay(key: _danmakuKey),
          _buildTopOverlay(),
          _buildBottomOverlay(),
          _buildChatOverlay(),
          _buildRightSideControlsOverlay(),
          Positioned(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_showOverlay,
              child: AnimatedOpacity(
                opacity: _showOverlay ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 300),
                child: _buildControlAndChatInputArea(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /*
   * 构建直播前控制界面
   */
  Widget _buildPreStreamControls() {
    return Stack(
      children: [
        // 1. 全局居中的输入内容
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '准备开始直播',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.black),
                ),
                const SizedBox(height: 30),
                TextField(
                  controller: _roomNameController,
                  decoration: InputDecoration(
                    labelText: '房间名称',
                    hintText: '给你的直播间起个名字...',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                  ),
                  style: const TextStyle(color: Colors.black),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: '房间密码 (可选)',
                    hintText: '设置密码以保护隐私',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: Colors.grey,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  style: const TextStyle(color: Colors.black),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: _startStream,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade700,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('开始推流',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),

        // 2. 顶部绝对定位的返回按钮
        Positioned(
          top: MediaQuery.of(context).padding.top,
          left: 10,
          child: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new,
                color: Colors.black, size: 22),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }

  /*
   * 隐藏 SnackBar
   */
  void _hideSnackBar() {
    if (!mounted) return;
    try {
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    } catch (e) {
      // 静默处理，防止在页面销毁时崩溃
    }
  }

  /*
   * 显示 SnackBar
   */
  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    try {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor:
                isError ? Colors.red.shade700 : Colors.blue.shade700,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      debugPrint('SnackBar Error: $e');
    }
  }

  /*
   * 停止重连定时器
   */
  void _stopReconnectionTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (mounted) {
      setState(() {
        _isReconnecting = false;
        _reconnectAttempt = 0;
      });
    }
    _hideSnackBar();
  }

  /*
   * 启动心跳定时器
   */
  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 20), (timer) {
      if (_channel != null) {
        // 显式指定 Map<String, dynamic> 避免类型推断错误导致崩溃
        final Map<String, dynamic> pingPayload = {
          'timestamp': DateTime.now().millisecondsSinceEpoch
        };
        _sendMessage({
          'type': 'ping',
          'payload': pingPayload
        });
      }
    });
  }

  /*
   * 停止心跳定时器
   */
  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  /*
   * 尝试重连
   */
  void _attemptReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (!mounted || !_isReconnecting) return;

    const int maxAttempts = 5;
    if (_reconnectAttempt >= maxAttempts) {
      _log('❌ 达到最大重连尝试次数，放弃重连。');
      _showSnackBar('无法重连到信令服务器，请检查网络后重试。', isError: true);
      setState(() {
        _isReconnecting = false;
        _reconnectAttempt = 0;
      });
      return;
    }
    final Duration delay =
        Duration(seconds: pow(2, _reconnectAttempt).toInt().clamp(2, 30));
    _log('⏳ 尝试在 ${delay.inSeconds} 秒后重连信令服务器 (第 ${_reconnectAttempt + 1} 次尝试)...');
    _showSnackBar('正在尝试重连信令服务器 (第 ${_reconnectAttempt + 1}/$maxAttempts 次)...',
        isError: false);

    _reconnectTimer = Timer(delay, () {
      if (!mounted) return;
      _reconnectAttempt++;
      _log('执行第 $_reconnectAttempt 次重连...');
      _connectToSignalingServer();
    });
  }

  /*
   * 构建顶部叠加层
   */
  Widget _buildTopOverlay() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !_showOverlay,
        child: AnimatedOpacity(
          opacity: _showOverlay ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 300),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black.withOpacity(0.6), Colors.transparent],
              ),
            ),
            padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 8,
                left: 16,
                right: 16,
                bottom: 8),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: _showExitConfirmationDialog,
                  tooltip: '结束直播',
                ),
                const SizedBox(width: 8),
                if (_isStreaming)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'LIVE',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                const SizedBox(width: 8),
                if (_currentRoomId != null)
                  Expanded(
                    child: Text(
                      _roomNameController.text.trim().isNotEmpty
                          ? _roomNameController.text.trim()
                          : '房间ID: ${_currentRoomId!.substring(0, 8)}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(width: 16),
                InkWell(
                  onTap: _isStreaming ? _showViewerListBottomSheet : null,
                  child: Row(
                    children: [
                      const Icon(Icons.people, color: Colors.white70, size: 20),
                      const SizedBox(width: 4),
                      Text(
                        '${_viewers.length}',
                        style:
                            const TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: Icon(
                      _showDanmaku ? Icons.comment : Icons.comment_outlined,
                      color: Colors.white),
                  tooltip: _showDanmaku ? '隐藏弹幕' : '显示弹幕',
                  onPressed: _toggleDanmaku,
                ),
                IconButton(
                  icon: const Icon(Icons.info_outline, color: Colors.white),
                  tooltip: '显示日志',
                  onPressed: _showLogsBottomSheet,
                ),
                IconButton(
                  icon: const Icon(Icons.cleaning_services, color: Colors.white),
                  tooltip: '清屏',
                  onPressed: _clearChatMessages,
                ),
                IconButton(
                  icon: const Icon(Icons.vpn_key, color: Colors.white),
                  tooltip: '管理房间密码',
                  onPressed: _isStreaming ? _showPasswordManagementDialog : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 构建底部叠加层
  Widget _buildBottomOverlay() {
    return Positioned(
      bottom: 60.0,
      left: 0,
      right: 0,
      child: AnimatedOpacity(
        opacity: _showOverlay ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 300),
        child: const SizedBox.shrink(),
      ),
    );
  }

  /// 构建右侧控制叠加层
  Widget _buildRightSideControlsOverlay() {
    return Positioned(
      bottom: 130.0,
      right: 16.0,

      child: IgnorePointer(
        ignoring: !_showOverlay,
        child: AnimatedOpacity(
          opacity: _showOverlay ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 300),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.4),
                  borderRadius:
                      BorderRadius.circular(24), 
                ),
                child: IconButton(
                  icon: Icon(_isMicrophoneMuted ? Icons.mic_off : Icons.mic,
                      color: Colors.white, size: 28),
                  tooltip: _isMicrophoneMuted ? '取消静音' : '静音',
                  onPressed: _isStreaming ? _toggleMicrophone : null,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: IconButton(
                  icon: Icon(_isCameraOn ? Icons.videocam_off : Icons.videocam,
                      color: Colors.white, size: 28),
                  tooltip: _isCameraOn ? '关闭摄像头' : '打开摄像头',
                  onPressed: _isStreaming ? _toggleCameraOnOff : null,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: IconButton(
                  icon: Icon(
                      _isFrontCamera ? Icons.camera_front : Icons.camera_rear,
                      color: Colors.white,
                      size: 28),
                  tooltip: _isFrontCamera ? '后置摄像头' : '前置摄像头',
                  onPressed: _isStreaming ? _toggleCamera : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建聊天叠加层
  Widget _buildChatOverlay() {
    return Positioned(
      bottom: 80,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !_showOverlay,
        child: AnimatedOpacity(
          opacity: _showOverlay ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 300),
          child: Container(
            height: 150,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _chatMessages.isEmpty
                ? null
                : ListView.builder(
                    reverse: true,
                    itemCount: _chatMessages.length,
                    itemBuilder: (context, index) {
                      final message =
                          _chatMessages[_chatMessages.length - 1 - index];
                      final sender = message['sender'];
                      final text = message['text'];
                      final isBroadcaster = message['isBroadcaster'] ?? false;
                      final isSystem = message['isSystem'] ??
                          false;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.0),
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSystem
                                  ? Colors.black.withOpacity(
                                      0.5)
                                  : isBroadcaster
                                      ? Colors.blue.withOpacity(0.7)
                                      : Colors.black.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text.rich(
                              TextSpan(
                                children: isSystem
                                    ? [
                                        TextSpan(
                                          text: '👏 $sender $text',
                                          style: TextStyle(
                                            fontWeight: FontWeight.normal,
                                            color: Colors.yellow[
                                                200],
                                          ),
                                        ),
                                      ]
                                    : [
                                        TextSpan(
                                          text: '$sender: ',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: isBroadcaster
                                                ? Colors.white
                                                : Colors.yellowAccent,
                                          ),
                                        ),
                                        TextSpan(
                                          text: text,
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  /// 构建控制和聊天输入区域
  Widget _buildControlAndChatInputArea() {
    return Container(
      padding: const EdgeInsets.all(8.0),
      color: Colors.black.withOpacity(0.5),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatInputController,
                    focusNode: _chatInputFocusNode,
                    style: const TextStyle(color: Colors.white),
                    maxLength: 100,
                    decoration: InputDecoration(
                      hintText: '请输入内容...',
                      hintStyle: TextStyle(color: Colors.grey[400]),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.2),
                      isDense: true,
                      counterText: "",
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(21.0),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(21.0),
                        borderSide:
                            BorderSide(color: Colors.blue.shade700, width: 2.0),
                      ),
                    ),
                    onSubmitted: _sendChatMessage,
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _sendChatMessage(_chatInputController.text),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade700,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20.0)),
                  ),
                  child: const Text('发送'),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  /// 显示日志底部弹窗
  void _showLogsBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.25,
          maxChildSize: 0.75,
          expand: false,
          builder: (BuildContext context, ScrollController scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      '事件日志',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      reverse: true,
                      itemCount: _logs.length,
                      itemBuilder: (context, index) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16.0, vertical: 4.0),
                          child: Text(
                            _logs[index],
                            style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                                fontFamily: 'monospace'),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// 清除聊天消息
  void _clearChatMessages() {
    if (!mounted) return;
    setState(() {
      _chatMessages.clear();
      _danmakuKey.currentState?.clearDanmakus();
    });
    _log('💬 聊天消息已清屏。');
  }

  /// 显示密码管理对话框
  void _showPasswordManagementDialog() {
    String? newPassword = _passwordController.text;
    bool dialogObscurePassword = true;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('管理房间密码'),
            content: TextField(
              controller: TextEditingController(text: newPassword)
                ..selection = TextSelection.fromPosition(
                    TextPosition(offset: newPassword?.length ?? 0)),
              onChanged: (value) {
                newPassword = value;
              },
              obscureText: dialogObscurePassword,
              decoration: InputDecoration(
                hintText: '输入新密码或留空以清除',
                suffixIcon: IconButton(
                  icon: Icon(
                    dialogObscurePassword
                        ? Icons.visibility_off
                        : Icons.visibility,
                    color: Colors.grey,
                  ),
                  onPressed: () {
                    setDialogState(() {
                      dialogObscurePassword = !dialogObscurePassword;
                    });
                  },
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                child: const Text('取消'),
                onPressed: () {
                  Navigator.of(context).pop();
                },
              ),
              TextButton(
                child: const Text('设置'),
                onPressed: () {
                  Navigator.of(context).pop();
                  _updateRoomPassword(newPassword);
                },
              ),
              if (newPassword != null && newPassword!.isNotEmpty)
                TextButton(
                  child: const Text('清除密码'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    _updateRoomPassword('');
                  },
                ),
            ],
          );
        });
      },
    );
  }

  /// 更新房间密码
  void _updateRoomPassword(String? password) {
    if (_currentRoomId == null) {
      _log('⚠️ 无法更新密码：未连接到任何房间。');
      _showSnackBar('无法更新密码：未连接到任何房间。', isError: true);
      return;
    }

    setState(() {
      _passwordController.text = password ?? '';
    });

    _sendMessage({
      'type': 'update-room-password',
      'payload': {
        'roomId': _currentRoomId,
        'password': _passwordController.text,
      }
    });
    _log('🔑 房间密码已更新为: ${password?.isEmpty ?? true ? '[无密码]' : '[已设置]'}');
    _showSnackBar('房间密码已更新。');
  }

  /// 显示观众列表底部弹窗
  void _showViewerListBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter modalSetState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.5,
              minChildSize: 0.25,
              maxChildSize: 0.75,
              expand: false,
              builder: (BuildContext scrollContext,
                  ScrollController scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: Colors.black87,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(16)),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Text(
                          '在线观众',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                      ),
                      Expanded(
                        child: _buildViewerList(modalSetState),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  /// 构建观众列表
  Widget _buildViewerList(StateSetter modalSetState) {
    if (_viewers.isEmpty) {
      return const Center(
        child: Text(
          '暂无观众',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return ListView.builder(
      itemCount: _viewers.length,
      itemBuilder: (context, index) {
        final viewerId = _viewers.keys.elementAt(index);
        final viewer = _viewers[viewerId]!;
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
          child: ListTile(
            title: Text(
              viewer.username,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text('ID: ${viewer.id.substring(0, 8)}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(viewer.isMuted ? Icons.mic_off : Icons.mic,
                      color: Colors.blue.shade700),
                  tooltip: viewer.isMuted ? '解除禁言' : '禁言',
                  onPressed: () => _toggleMute(viewerId, modalSetState),
                ),
                IconButton(
                  icon: const Icon(Icons.exit_to_app, color: Colors.red),
                  tooltip: '踢人',
                  onPressed: () => _kickUser(viewerId),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}