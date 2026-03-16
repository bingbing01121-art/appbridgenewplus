/// 该文件实现了直播观众端的核心功能和 UI [ViewerPage]。
/// 它负责与信令服务器建立连接、发现和加入可用的直播房间、
/// 接收主播的音视频流和数据通道消息（如聊天、点赞、礼物）。
/// 此外，它还提供了观众的昵称管理、房间列表显示、密码验证、
/// 弹幕显示、聊天互动以及接收主播的踢人或禁言通知等功能。
import 'dart:async';
import 'gift_animation_widget.dart';
import 'heart_animation_widget.dart';
import '../appbridgenew.dart';
import 'dart:convert';
import 'dart:math';
import 'package:appbridgenewplus/webrtc_live/danmaku_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:uuid/uuid.dart';
import 'webrtc_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

/*
 * 观众页面
 */
class ViewerPage extends StatefulWidget {
  /*
   * ViewerPage 构造函数
   */
  const ViewerPage({super.key});

  @override
  // 创建状态
  State<ViewerPage> createState() => _ViewerPageState();
}

/*
 * 观众页面的状态管理
 */
class _ViewerPageState extends State<ViewerPage> {
  // 信令服务器 URL
  final String _signalingServerUrl = WebRTCConfig.signalingServerUrl;

  // AppBridge 插件实例
  final _appbridgenewPlugin = Appbridgenew();

  // RTCPeerConnection 实例
  RTCPeerConnection? _peerConnection;

  // 远程视频渲染器
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  // WebSocket 通道
  WebSocketChannel? _channel;

  // RTCDataChannel 实例
  RTCDataChannel? _dataChannel;

  // PeerConnection 重连尝试次数
  int _peerConnectionReconnectAttempts = 0;

  // PeerConnection 最大重连尝试次数
  static const int _maxPeerConnectionReconnectAttempts = 10;

  // PeerConnection 重连基础延迟
  static const Duration _peerConnectionReconnectBaseDelay =
      Duration(seconds: 3);

  // 连接状态消息
  String _connectionStatusMessage = '';

  // 用户名
  String _username = '观众';

  // 主播 ID
  String? _broadcasterId;

  // 聊天是否禁言
  bool _chatMuted = false;

  // SharedPreferences 实例
  late SharedPreferences _prefs;

  // 是否显示弹幕
  bool _showDanmaku = true;

  // 持久 ID
  String? _persistentId;

  // 是否显示叠加层
  bool _showOverlay = true;

  // 聊天消息列表
  List<Map<String, dynamic>> _chatMessages = [];

  // 是否正在尝试信令重连
  bool _isAttemptingSignalingReconnect = false;

  // 信令重连尝试次数
  int _signalingReconnectAttempts = 0;

  // 信令最大重连尝试次数
  static const int _maxSignalingReconnectAttempts = 5;

  // 信令重连基础延迟
  static const Duration _signalingReconnectBaseDelay = Duration(seconds: 2);

  // PeerConnection 重连标志
  bool _isAttemptingPeerReconnect = false;

  // 聊天输入控制器
  final TextEditingController _chatInputController = TextEditingController();

  // 聊天输入焦点节点
  final FocusNode _chatInputFocusNode = FocusNode();

  // 日志列表
  List<String> _logs = [];

  // 弹幕叠加层键
  final GlobalKey<DanmakuOverlayState> _danmakuKey =
      GlobalKey<DanmakuOverlayState>();

  // 可用房间列表
  List<Map<String, dynamic>> _availableRooms = [];

  // 是否正在获取房间列表
  bool _isFetchingRooms = false;

  // 主播是否正在重连
  bool _isBroadcasterReconnecting = false;

  // 直播间是否已关闭（主播主动断开）
  bool _isRoomClosed = false;

  // 选定的房间 ID
  String? _selectedRoomId;

  // 连接的观众列表
  List<Map<String, dynamic>> _viewerList = [];

  // 之前的观众列表（用于比较）
  List<Map<String, dynamic>> _previousViewerList = [];

  // 动态 ICE 服务器列表
  List<Map<String, dynamic>> _dynamicIceServers = [];

  // 动画组件列表
  final List<Widget> _animationWidgets = [];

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
    _log('🟢 _ViewerPageState initState called.');
    initRenderers();
    _initSharedPreferences();
    _previousViewerList = [];
    // 开启屏幕常亮
    _appbridgenewPlugin.initLiveStream("viewer", "");
  }

  @override
  void dispose() {
    _log('🔴 _ViewerPageState dispose called.');
    // 恢复自动息屏
    _appbridgenewPlugin.stopLiveStream(_selectedRoomId ?? "viewer");
    
    // 1. 获取并停止远程流的所有轨道
    final remoteStream = _remoteRenderer.srcObject;
    remoteStream?.getTracks().forEach((track) {
      track.stop();
    });
    
    // 2. 解绑渲染器并释放
    _remoteRenderer.srcObject = null;
    _remoteRenderer.dispose();

    // 3. 关闭连接和通道
    _peerConnection?.close();
    _peerConnection = null;
    _channel?.sink.close();
    _dataChannel?.close();
    
    _chatInputController.dispose();
    _chatInputFocusNode.dispose();
    _chatCooldownTimer?.cancel();
    super.dispose();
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
      _connectionStatusMessage = message;
    });
  }

  /*
   * 初始化渲染器
   */
  Future<void> initRenderers() async {
    _log("正在初始化远程渲染器。");
    await _remoteRenderer.initialize();
  }

  /*
   * 初始化 SharedPreferences
   */
  Future<void> _initSharedPreferences() async {
    _log("正在初始化 SharedPreferences 和持久 ID/用户名。");
    _prefs = await SharedPreferences.getInstance();
    _persistentId = _prefs.getString('viewer_persistent_id');
    if (_persistentId == null || _persistentId!.isEmpty) {
      _persistentId = const Uuid().v4();
      await _prefs.setString('viewer_persistent_id', _persistentId!);
      _log("生成新的持久 ID: ");
      _log(_persistentId!.substring(0, 8));
    } else {
      _log("加载持久 ID: ");
      _log(_persistentId!.substring(0, 8));
    }
    final savedUsername = _prefs.getString('viewer_username');
    if (savedUsername != null && savedUsername.isNotEmpty) {
      setState(() {
        _username = savedUsername;
      });
      _log("加载用户名: $_username");
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _log("加载用户名后连接信令服务器。");
        _connectToSignalingServer();
      });
    } else {
      _log("未找到用户名。正在提示用户。");
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _promptForUsername();
      });
    }
  }

  /*
   * 提示输入用户名
   */
  Future<void> _promptForUsername() async {
    _log("显示用户名提示对话框。");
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
          : '观众${DateTime.now().millisecondsSinceEpoch % 1000}';
    });
    _log("用户输入用户名: $_username。正在保存并连接。");
    await _prefs.setString('viewer_username', _username);
    if (_persistentId == null || _persistentId!.isEmpty) {
      _persistentId = const Uuid().v4();
      await _prefs.setString('viewer_persistent_id', _persistentId!);
    }
    _connectToSignalingServer();
  }

  /*
   * 连接信令服务器
   */
  void _connectToSignalingServer() {
    if (_isAttemptingSignalingReconnect) {
      _log('📡 已经在尝试重新连接信令服务器，请稍候...');
      return;
    }
    _log('📡 连接到信令服务器: $_signalingServerUrl');
    try {
      _channel = WebSocketChannel.connect(Uri.parse(_signalingServerUrl));
      _log('✅ WebSocket 连接尝试已发起。');
      _appbridgenewPlugin.emitEvent('live.ready', {});
      setState(() {
        _isAttemptingSignalingReconnect = false;
        _signalingReconnectAttempts = 0;
      });
      _channel?.stream.listen(
        (message) {
          _log('📩 收到原始信令消息: $message');
          _handleSignalingMessage(jsonDecode(message));
        },
        onDone: () {
          _log('🔌 WebSocket 连接已关闭。');
          _reconnectSignaling();
        },
        onError: (error) {
          _log('❌ WebSocket 连接错误: $error');
          _appbridgenewPlugin
              .emitEvent('live.error', {'message': error.toString()});
          _reconnectSignaling();
        },
      );
      _sendMessage({
        'type': 'register',
        'payload': {
          'role': 'viewer',
          'username': _username,
          'persistentId': _persistentId
        }
      });
      _log(
          '👋 live.audience.register → 正在注册为观众"$_username" (ID: ${_persistentId!.substring(0, 8)})');
      _appbridgenewPlugin.emitEvent('live.audience.join',
          {'viewerId': _persistentId, 'username': _username});
      _sendMessage({'type': 'request-ice-servers', 'payload': {}});
      _log('⏳ 已发送注册和ICE服务器请求。');
    } catch (e) {
      _log('❌ 连接信令服务器失败 (catch): $e');
      _reconnectSignaling();
    }
  }

  /*
   * 重新连接信令服务器
   */
  void _reconnectSignaling() async {
    if (_isAttemptingSignalingReconnect) return;
    if (!mounted) return;

    setState(() {
      _isAttemptingSignalingReconnect = true;
    });

    if (_signalingReconnectAttempts >= _maxSignalingReconnectAttempts) {
      _log('❌ 达到信令服务器最大重连次数，停止重试。');
      _appbridgenewPlugin
          .emitEvent('live.error', {'message': '达到信令服务器最大重连次数，停止重试。'});
      if (!mounted) return;
      setState(() {
        _isAttemptingSignalingReconnect = false;
      });
      return;
    }
    _signalingReconnectAttempts++;
    final delay = _signalingReconnectBaseDelay * _signalingReconnectAttempts;
    _log(
        '⏳ 尝试在 ${delay.inSeconds} 秒后重连信令服务器 (第 $_signalingReconnectAttempts 次)...');
    await Future.delayed(delay);

    if (!mounted) return;
    _connectToSignalingServer();
  }

  /*
   * 获取房间列表
   */
  void _fetchRoomList() {
    _log('📡 正在请求房间列表...');
    setState(() {
      _isFetchingRooms = true;
    });
    _sendMessage({'type': 'list-rooms', 'payload': {}});
  }

  /*
   * 加入房间
   */
  void _joinRoom(String roomId, String? password) {
    _log('🚪 正在尝试加入房间: $roomId');
    setState(() {
      _selectedRoomId = roomId;
    });
    _sendMessage({
      'type': 'join-room',
      'payload': {'roomId': roomId, 'password': password}
    });
  }

  /*
   * 显示密码对话框并加入房间
   */
  Future<void> _showPasswordDialogAndJoin(
      String roomId, bool isPasswordProtected) async {
    if (!isPasswordProtected) {
      _joinRoom(roomId, null);
      return;
    }

    String? enteredPassword = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        String? inputPassword;
        bool dialogObscurePassword = true;
        final TextEditingController passwordController =
            TextEditingController();

        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('请输入房间密码'),
            content: TextField(
              controller: passwordController,
              autofocus: true,
              obscureText: dialogObscurePassword,
              onChanged: (value) {
                inputPassword = value;
              },
              decoration: InputDecoration(
                hintText: '密码',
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
                child: const Text('加入'),
                onPressed: () {
                  Navigator.of(context).pop(inputPassword);
                },
              ),
            ],
          );
        });
      },
    );

    if (enteredPassword != null && enteredPassword.isNotEmpty) {
      _joinRoom(roomId, enteredPassword);
    } else {
      _log('⚠️ 未输入密码，取消加入房间。');
    }
  }

  /*
   * 发送消息
   */
  void _sendMessage(Map<String, dynamic> message) {
    if (_channel?.sink != null && _persistentId != null) {
      if (!message.containsKey('payload')) {
        message['payload'] = {};
      }
      message['payload']['senderId'] = _persistentId;
      try {
        _channel!.sink.add(jsonEncode(message));
        _log('⬆️ 已发送消息: ${message['type']}');
      } catch (e) {
        _log('❌ 发送消息失败 "${message['type']}"，信令通道可能已关闭: $e');
      }
    } else {
      _log('⚠️ 无法发送消息 "${message['type']}"，信令通道未初始化或持久ID缺失。');
    }
  }

  /*
   * 处理信令消息
   */
  Future<void> _handleSignalingMessage(Map<String, dynamic> message) async {
    _log('📩 收到信令消息: ${message['type']}');
    final payload = message['payload'];

    final messageType = message['type'] as String?;
    if (messageType != null) {}

    switch (message['type']) {
      case 'registered':
        _log('✍️  用户注册成功。');
        _appbridgenewPlugin.emitEvent('live.audience.join',
            {'viewerId': _persistentId, 'username': _username});
        if (payload['iceServers'] != null) {
          setState(() {
            _dynamicIceServers =
                List<Map<String, dynamic>>.from(payload['iceServers']);
          });
          _log('📋 从注册消息中收到 ICE 服务器配置: ${jsonEncode(_dynamicIceServers)}');
        } else {
          _log('⚠️ 注册消息中未包含 ICE 服务器配置，将使用默认配置。');
        }
        _fetchRoomList();
        break;
      case 'room-list':
        _log('📋 收到房间列表。');
        setState(() {
          // 过滤掉 isReconnecting 为 true 的房间，确保只显示活跃直播间
          final allRooms = List<Map<String, dynamic>>.from(payload['rooms'] ?? []);
          _availableRooms = allRooms.where((room) {
            final isReconnecting = room['isReconnecting'] == true || room['status'] == 'reconnecting';
            return !isReconnecting;
          }).toList();
          _isFetchingRooms = false;
        });
        if (_availableRooms.isEmpty) {
          _log('ℹ️ 当前没有可用房间（或所有房间均在重连中）。');
        } else {
          _log('✅ 找到 ${_availableRooms.length} 个可用活跃房间。');
        }
        break;
      case 'joined-room':
        _log('🚪 成功加入房间: ${payload['roomId']}');
        // 观众加入房间成功，触发 iOS 禁止息屏逻辑
        _appbridgenewPlugin.initLiveStream(payload['roomId'], _signalingServerUrl);
        
        _appbridgenewPlugin.emitEvent('live.audience.join', {
          'viewerId': _persistentId,
          'username': _username,
          'roomId': payload['roomId']
        });
        setState(() {
          _broadcasterId = payload['broadcasterId'];
        });
        _log('等待主播的 Offer...');
        break;
      case 'offer':
        _handleOffer(payload);
        break;
      case 'candidate':
        _handleCandidate(payload);
        break;
      case 'broadcaster-disconnected':
        _log('🛑 主播已暂时断开连接，正在等待重连...');
        setState(() {
          _isBroadcasterReconnecting = true;
        });
        _appbridgenewPlugin.emitEvent('live.connection.change', {
          'type': 'broadcaster-status',
          'state': 'disconnected',
          'roomId': _selectedRoomId
        });
        // 不再调用 _resetForNewRoomSelection()，保持在直播间显示最后画面或加载中
        break;

      case 'broadcaster-rejoined':
        _log('✅ 主播已重连成功！正在尝试恢复视频流...');
        setState(() {
          _isBroadcasterReconnecting = false;
        });
        // 关键：必须关闭并清理旧的 PeerConnection 才能接收新流
        _peerConnection?.close();
        _peerConnection = null;
        _dataChannel?.close();
        _dataChannel = null;
        _remoteRenderer.srcObject = null;
        
        setState(() {
          _broadcasterId = payload['broadcasterId'];
        });
        _log('📡 已重置连接状态，等待主播发送新 Offer...');
        break;

      case 'room-closed':
        _log('🚪 房间已关闭。');
        _appbridgenewPlugin.emitEvent('live.audience.leave', {
          'broadcasterId': _broadcasterId,
          'reason': 'room-closed',
          'roomId': _selectedRoomId
        });
        
        // 显示直播间关闭提示
        setState(() {
          _isBroadcasterReconnecting = false; // 取消重连提示
          _isRoomClosed = true;
        });

        // 2秒后重置状态并退出页面
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) {
            _resetForNewRoomSelection();
            Navigator.of(context).pop();
          }
        });
        break;
      case 'kicked':
        _log('👢 ${payload['reason']}');
        _appbridgenewPlugin.emitEvent('live.audience.leave', {
          'broadcasterId': _broadcasterId,
          'reason': 'kicked',
          'message': payload['reason'],
          'roomId': _selectedRoomId
        });
        setState(() {
          _connectionStatusMessage = '';
          _selectedRoomId = null;
          _availableRooms.clear();
          _remoteRenderer.srcObject = null;
          _broadcasterId = null;
        });
        _peerConnection?.close();
        _peerConnection = null;
        _dataChannel?.close();
        setState(() {
          _isAttemptingPeerReconnect = false;
          _peerConnectionReconnectAttempts = 0;
          _isAttemptingSignalingReconnect = false;
          _signalingReconnectAttempts = 0;
        });

        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (BuildContext context) {
            return AlertDialog(
              title: const Text('你已被踢出直播间'),
              content: Text('${payload['reason'] ?? '您已违反社区规定，被主播移出直播间。'}'),
              actions: <Widget>[
                TextButton(
                  child: const Text('确定'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(this.context).pop();
                  },
                ),
              ],
            );
          },
        );
        break;
      case 'viewer-muted-status':
        final bool isMuted = payload['isMuted'];
        _log('${isMuted ? '🚫' : '✅'} 您已被主播${isMuted ? '禁言' : '解除禁言'} (信令)。');
        _appbridgenewPlugin.emitEvent('live.chat.moderation', {
          'action': isMuted ? 'mute-chat' : 'unmute-chat',
          'targetId': _persistentId,
          'isMuted': isMuted,
          'roomId': _selectedRoomId
        });
        setState(() {
          _chatMuted = isMuted;
        });
        break;
      case 'error':
        final errorMessage = payload['message'] ?? '未知错误';
        final errorCode = payload['code'];
        _log('❌ 收到服务器错误: $errorMessage (代码: $errorCode)');

        if (errorCode == 'PASSWORD_INCORRECT' ||
            errorCode == 'ROOM_NOT_FOUND') {
          setState(() {
            _selectedRoomId = null;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.red,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('错误: $errorMessage'),
              backgroundColor: Colors.red,
            ),
          );
        }
        break;
      case 'viewer-list-update':
        _log('📋 收到观众列表更新。 Payload: ${jsonEncode(payload['viewers'])}');
        final newViewerList =
            List<Map<String, dynamic>>.from(payload['viewers'] ?? []);

        setState(() {
          if (_previousViewerList.isNotEmpty) {
            final Set<String> previousViewerIds =
                _previousViewerList.map((v) => v['id'] as String).toSet();
            for (var viewer in newViewerList) {
              if (viewer['role'] == 'viewer' &&
                  !previousViewerIds.contains(viewer['id'])) {
                _chatMessages.add({
                  'sender': viewer['username'],
                  'text': ' 加入了直播间',
                  'isSystem': true,
                });
                _danmakuKey.currentState?.addDanmaku(DanmakuMessage(
                  id: '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
                  content: '✨ ${viewer['username']} 加入了直播间',
                  sender: '系统',
                  isSystem: true,
                ));
              }
            }
          }
          _viewerList = newViewerList;
          _previousViewerList = List.from(newViewerList);
        });
        _log('📋 _viewerList 更新后长度: ${_viewerList.length}');
        break;

      default:
        _log('⚠️ 未知信令消息类型: ${message['type']}');
    }
  }

  /*
   * 创建 PeerConnection
   */
  Future<void> _createPeerConnection() async {
    _log('🤝 正在创建 PeerConnection...');
    final configuration = <String, dynamic>{
      'iceServers': _dynamicIceServers.isNotEmpty
          ? _dynamicIceServers
          : [
              {
                'urls': 'turn:free.expressturn.com:3478',
                'username': '000000002083731046',
                'credential': 'TdVAt2sxiCAHykqamrJw3NtQkUw='
              },
              {
                'urls': 'turn:free.expressturn.com:3478',
                'username': '000000002083647736',
                'credential': '4rrveXxVAGyhGl7lorJasxF1aZ4='
              },
              {'urls': 'stun:stun.l.google.com:19302'},
              {'urls': 'stun:stun1.l.google.com:19302'},
              {
                'urls': 'turn:stun.l.google.com:19302?transport=udp',
                'username': 'flutter',
                'credential': 'webrtc'
              },
            ]
    };

    _peerConnection = await createPeerConnection(configuration, {});
    _log('✅ PeerConnection 创建成功。');

    _peerConnection?.onConnectionState = (state) {
      _log('🔄 live.connection.change → PeerConnection 状态: $state');
      _appbridgenewPlugin.emitEvent('live.connection.change', {
        'type': 'peerConnectionState',
        'state': state.toString(),
        'broadcasterId': _broadcasterId,
        'roomId': _selectedRoomId
      });
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _log('👋 live.audience.leave → 直播连接已关闭。');
        _appbridgenewPlugin.emitEvent('live.audience.leave', {
          'viewerId': _persistentId,
          'broadcasterId': _broadcasterId,
          'roomId': _selectedRoomId
        });
        _broadcasterId = null;
        _peerConnection = null;
        _remoteRenderer.srcObject = null;
        _log('🔴 PeerConnection 已完全关闭并清理。');
      } else if (state ==
              RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _log('⚠️ PeerConnection 状态为 $state。尝试重连...');
        _appbridgenewPlugin.emitEvent('live.connection.change', {
          'type': 'peerConnectionState',
          'state': state.toString(),
          'broadcasterId': _broadcasterId,
          'roomId': _selectedRoomId,
          'details': '尝试重连'
        });
        _log('🟡 PeerConnection 处于非连接/失败状态。');
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _log('🟢 PeerConnection 已连接！');
      }
    };
    _peerConnection?.onIceConnectionState = (state) {
      _log('📡 ICE 连接状态: $state');
      _appbridgenewPlugin.emitEvent('live.connection.change', {
        'type': 'iceConnectionState',
        'state': state.toString(),
        'broadcasterId': _broadcasterId,
        'roomId': _selectedRoomId
      });
    };
    _peerConnection?.onIceCandidate = (candidate) {
      _log('⬆️ 发送 ICE Candidate...');
      _sendMessage({
        'type': 'candidate',
        'payload': {'targetId': _broadcasterId, 'candidate': candidate.toMap()}
      });
    };
    _peerConnection?.onTrack = (RTCTrackEvent event) {
      _log('▶️ live.play → 收到远程媒体流，开始播放直播。');
      _appbridgenewPlugin.emitEvent('live.play',
          {'broadcasterId': _broadcasterId, 'roomId': _selectedRoomId});
      if (event.track.kind == 'video') {
        _remoteRenderer.srcObject = event.streams[0];
        _log('✅ 远程视频流已分配给渲染器: ${event.streams[0]?.id}');
      }
    };
    _peerConnection?.onDataChannel = (channel) {
      _dataChannel = channel;
      _log('💬 数据通道已创建。');
      _dataChannel?.onDataChannelState = (state) {
        _log('💬 数据通道状态: $state');
        _appbridgenewPlugin.emitEvent('live.connection.change', {
          'type': 'dataChannelState',
          'state': state.toString(),
          'broadcasterId': _broadcasterId,
          'roomId': _selectedRoomId
        });
      };
      _dataChannel?.onMessage = (data) {
        _log('✉️ 收到数据通道消息: ${data.text}');
        _handleDataChannelMessage(jsonDecode(data.text));
      };
    };
  }

  /*
   * 处理 Offer
   */
  Future<void> _handleOffer(Map<String, dynamic> payload) async {
    _log('处理 Offer 消息...');
    if (_peerConnection != null) {
      _log('⚠️ 已存在一个 PeerConnection，忽略新的 Offer。');
      return;
    }
    _broadcasterId = payload['senderId'];
    _log('主播ID: $_broadcasterId');
    await _createPeerConnection();
    _log('🤝 收到主播 "$_broadcasterId" 的 Offer，正在设置远端描述...');
    await _peerConnection!.setRemoteDescription(RTCSessionDescription(
        payload['offer']['sdp'], payload['offer']['type']));
    _log('📄 正在创建 Answer...');
    var answer = await _peerConnection!.createAnswer();
    answer.sdp = _setCodecPreferences(answer.sdp!, 'VP8');
    // 限制观众接收码率为 800kbps，降低服务器压力
    answer.sdp = _setBandwidthLimit(answer.sdp!, 800); 
    await _peerConnection!.setLocalDescription(answer);
    _log('⬆️ 将 Answer 发送给信令服务器...');
    _sendMessage({
      'type': 'answer',
      'payload': {'targetId': _broadcasterId, 'answer': answer.toMap()}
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
   * 在 SDP 中设置码率限制和播放延迟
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
      // 1. 设置带宽限制 (b=AS:xxx)
      lines.insert(mVideoIndex + 1, 'b=AS:$bitrateKbps');
      lines.insert(mVideoIndex + 2, 'b=TIAS:${bitrateKbps * 1000}');
      
      // 2. 注入播放延迟参数 (playout-delay: min max)
      // 这里的 5000 表示 5 秒延迟，旨在提供类似“缓存”的效果以应对抖动，减轻服务器压力
      lines.insert(mVideoIndex + 3, 'a=playout-delay:5000 5000');
    }

    return lines.join('\r\n');
  }

  /*
   * 处理 Candidate
   */
  Future<void> _handleCandidate(Map<String, dynamic> payload) async {
    _log('处理 Candidate 消息...');
    if (_peerConnection == null) return;
    final candidate = RTCIceCandidate(
      payload['candidate']['candidate'],
      payload['candidate']['sdpMid'],
      payload['candidate']['sdpMLineIndex'],
    );
    _log('📍 收到 ICE Candidate，正在添加...');
    await _peerConnection!.addCandidate(candidate);
  }

  /*
   * 处理数据通道消息
   */
  void _handleDataChannelMessage(Map<String, dynamic> msg) {
    final payload = msg['payload'];
    switch (msg['type']) {
      case 'live.chat.message':
        _log(
            '💬 live.chat.message → 收到新弹幕: [${payload['user']}] ${payload['text']}');
        _appbridgenewPlugin.emitEvent('live.chat.message', {
          'sender': payload['user'],
          'message': payload['text'],
          'roomId': _selectedRoomId
        });
        final isBroadcaster = payload['user'] == '主播';

        if (mounted) {
          setState(() {
            _chatMessages.add({
              'sender': payload['user'],
              'text': payload['text'],
              'isBroadcaster': isBroadcaster,
            });
          });
        }

        _danmakuKey.currentState?.addDanmaku(DanmakuMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
          content:
              isBroadcaster ? '(主播) ${payload['text']}' : '${payload['text']}',
          sender: payload['user'],
          isFromBroadcaster: isBroadcaster,
        ));
        break;
      case 'live.like':
        _log('👍 live.like → 收到点赞来自: ${payload['user']}');
        _appbridgenewPlugin.emitEvent('live.like',
            {'sender': payload['user'], 'roomId': _selectedRoomId});
        if (mounted) {
          setState(() {
            _chatMessages.add({
              'sender': payload['user'],
              'text': '点了一个赞 👍',
              'isSystem': true,
            });
          });
        }
        _showGiftAnimation(payload['user'], '点赞 👍');
        break;
      case 'live.gift.send':
        _log(
            '🎁 live.gift.receive → 收到礼物 [${payload['giftId']}] 来自: ${payload['user']}');
        _appbridgenewPlugin.emitEvent('live.gift.send', {
          'sender': payload['user'],
          'giftId': payload['giftId'],
          'count': 1,
          'roomId': _selectedRoomId
        });
        if (mounted) {
          setState(() {
            _chatMessages.add({
              'sender': payload['user'],
              'text': '送出了 火箭 🚀',
              'isSystem': true,
            });
          });
        }
        _danmakuKey.currentState?.addDanmaku(DanmakuMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
          content: '🎁 ${payload['user']} 送出了 火箭 🚀',
          sender: payload['user'],
          isSystem: true,
        ));
        _showGiftAnimation(payload['user'], '火箭 🚀');
        break;
      case 'live.anchor.mute':
        _log('🔇 live.anchor.mute → 主播已静音');
        _appbridgenewPlugin.emitEvent('live.anchor.mute', {
          'anchorId': _broadcasterId,
          'isMuted': true,
          'roomId': _selectedRoomId
        });
        break;
      case 'live.anchor.unmute':
        _log('🔊 live.anchor.unmute → 主播已取消静音');
        _appbridgenewPlugin.emitEvent('live.anchor.unmute', {
          'anchorId': _broadcasterId,
          'isMuted': false,
          'roomId': _selectedRoomId
        });
        break;
      case 'moderation':
        _handleModerationMessage(payload);
        break;
      default:
        _log('⚠️ 未知数据通道消息: ${msg['type']}');
    }
  }

  /*
   * 处理审核消息
   */
  void _handleModerationMessage(Map<String, dynamic> payload) {
    if (payload['action'] == 'mute-chat') {
      _log('🚫 live.chat.moderation → 您已被主播禁言。');
      setState(() {
        _chatMuted = true;
      });
    } else if (payload['action'] == 'unmute-chat') {
      _log('✅ live.chat.moderation → 您已被主播解除禁言。');
      setState(() {
        _chatMuted = false;
      });
    }
  }

  /*
   * 显示 SnackBar
   */
  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : Colors.blue.shade700,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /*
   * 发送聊天消息
   */
  void _sendChatMessage(String text) {
    if (text.isEmpty) return;
    if (_chatMuted) {
      _showSnackBar('您已被禁言，无法发送消息。', isError: true);
      return;
    }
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

    if (_dataChannel != null &&
        _dataChannel!.state == RTCDataChannelState.RTCDataChannelOpen) {
      _dataChannel!.send(RTCDataChannelMessage(jsonEncode({
        'type': 'live.chat.message',
        'payload': {'user': _username, 'text': text}
      })));
      _log('💬 (我): $text');
      _appbridgenewPlugin.emitEvent('live.chat.message',
          {'sender': _username, 'message': text, 'roomId': _selectedRoomId});

      if (mounted) {
        setState(() {
          _chatMessages.add({
            'sender': _username,
            'text': text,
            'isBroadcaster': false,
          });
        });
      }
      _danmakuKey.currentState?.addDanmaku(DanmakuMessage(
        id: '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
        content: '(我) $text',
        sender: _username,
      ));
      _chatInputController.clear();
      _chatInputFocusNode.unfocus();
    } else {
      _log('❌ 数据通道未开启，无法发送消息。');
      _chatInputController.clear();
      _chatInputFocusNode.unfocus();
    }
  }

  /*
   * 发送点赞
   */
  void _sendLike() {
    if (_dataChannel != null &&
        _dataChannel!.state == RTCDataChannelState.RTCDataChannelOpen) {
      _dataChannel!.send(RTCDataChannelMessage(jsonEncode({
        'type': 'live.like',
        'payload': {'user': _username}
      })));
      _log('👍 (我): 点了个赞');
      _appbridgenewPlugin.emitEvent(
          'live.like', {'sender': _username, 'roomId': _selectedRoomId});
      if (mounted) {
        setState(() {
          _chatMessages.add({
            'sender': _username,
            'text': '点了一个赞 👍',
            'isSystem': true,
          });
        });
      }
    } else {
      _log('❌ 数据通道未开启，无法发送点赞。');
    }
  }

  /*
   * 发送礼物
   */
  void _sendGift(String giftId) {
    if (_dataChannel != null &&
        _dataChannel!.state == RTCDataChannelState.RTCDataChannelOpen) {
      _dataChannel!.send(RTCDataChannelMessage(jsonEncode({
        'type': 'live.gift.send',
        'payload': {'user': _username, 'giftId': giftId, 'count': 1}
      })));
      _log('🎁 (我): 送出了 $giftId');
      _appbridgenewPlugin.emitEvent('live.gift.send', {
        'sender': _username,
        'giftId': giftId,
        'count': 1,
        'roomId': _selectedRoomId
      });
      if (mounted) {
        setState(() {
          _chatMessages.add({
            'sender': _username,
            'text': '送出了 火箭 🚀',
            'isSystem': true,
          });
        });
      }
    } else {
      _log('❌ 数据通道未开启，无法发送礼物。');
    }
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
   * 重新加入直播流
   */
  void _rejoinStream() {
    _log('🔄 尝试重新加入直播间...');
    _resetForNewRoomSelection();
    _connectToSignalingServer();
  }

  /*
   * 重置房间选择状态
   */
  void _resetForNewRoomSelection() {
    _log('重置房间选择状态...');
    // 恢复息屏
    if (_selectedRoomId != null) {
      _appbridgenewPlugin.stopLiveStream(_selectedRoomId!);
    }
    
    _peerConnection?.close();
    _peerConnection = null;
    _dataChannel?.close();
    _broadcasterId = null;
    _remoteRenderer.srcObject = null;
    setState(() {
      _isAttemptingPeerReconnect = false;
      _peerConnectionReconnectAttempts = 0;
      _isAttemptingSignalingReconnect = false;
      _signalingReconnectAttempts = 0;
      _isRoomClosed = false;
    });
    _selectedRoomId = null;
    _availableRooms.clear();
    _viewerList.clear();
    setState(() {});
  }

  /*
   * 构建顶部叠加层
   */
  Widget _buildTopOverlay() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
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
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () {
                  Navigator.of(context).pop();
                },
                tooltip: '返回',
              ),
              const SizedBox(width: 8),
              if (_broadcasterId != null)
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
              if (_broadcasterId != null)
                Expanded(
                  child: Text(
                    '主播: ${_broadcasterId!.substring(0, 8)}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(width: 16),
              IconButton(
                icon: Icon(
                    _showDanmaku ? Icons.comment : Icons.comment_outlined,
                    color: Colors.white,
                    size: 20),
                tooltip: _showDanmaku ? '隐藏弹幕' : '显示弹幕',
                onPressed: _toggleDanmaku,
              ),
              IconButton(
                icon: const Icon(Icons.info_outline,
                    color: Colors.white, size: 20),
                tooltip: '显示日志',
                onPressed: _showLogsBottomSheet,
              ),
              InkWell(
                onTap:
                    _selectedRoomId != null ? _showViewerListBottomSheet : null,
                child: Row(
                  children: [
                    const Icon(Icons.people, color: Colors.white70, size: 20),
                    const SizedBox(width: 4),
                    Text(
                      '${_viewerList.length}',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.cleaning_services,
                    color: Colors.white, size: 20),
                tooltip: '清屏',
                onPressed: _clearChatMessages,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /*
   * 构建点赞和礼物按钮叠加层
   */
  Widget _buildLikeGiftButtonsOverlay() {
    return Positioned(
      bottom: 112.0,
      right: 6.0,
      child: AnimatedOpacity(
        opacity: _showOverlay ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 300),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ElevatedButton(
              onPressed: () {
                _sendLike();
                _showGiftAnimation(_username, '点赞 👍');
              },
              style: ElevatedButton.styleFrom(
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(10),
                backgroundColor: Colors.pink.shade600,
                foregroundColor: Colors.white,
              ),
              child: const Icon(Icons.thumb_up, size: 28),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () {
                _sendGift('rocket');
                _showGiftAnimation(_username, '火箭 🚀');
              },
              style: ElevatedButton.styleFrom(
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(10),
                backgroundColor: Colors.purple.shade600,
                foregroundColor: Colors.white,
              ),
              child: const Icon(Icons.card_giftcard, size: 28),
            ),
          ],
        ),
      ),
    );
  }

  /*
   * 构建底部聊天和互动区域
   */
  Widget _buildBottomChatAndInteractionArea() {
    return Container(
      padding: const EdgeInsets.all(8.0),
      color: Colors.black.withOpacity(0.5),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _chatInputController,
                focusNode: _chatInputFocusNode,
                enabled: !_chatMuted,
                style: const TextStyle(color: Colors.white),
                maxLength: 100,
                decoration: InputDecoration(
                  hintText: _chatMuted ? "您已被禁言" : "请输入内容...",
                  hintStyle: TextStyle(color: Colors.grey[400]),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.2),
                  isDense: true,
                  counterText: "",
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                onSubmitted: (text) {
                  if (!_chatMuted && text.isNotEmpty) {
                    _sendChatMessage(text);
                    _chatInputController.clear();
                    _chatInputFocusNode.unfocus();
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _chatMuted
                  ? null
                  : () {
                      if (!_chatMuted && _chatInputController.text.isNotEmpty) {
                        _sendChatMessage(_chatInputController.text);
                        _chatInputController.clear();
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20.0)),
              ),
              child: const Text('发送'),
            ),
          ],
        ),
      ),
    );
  }

  /*
   * 构建聊天叠加层
   */
  Widget _buildChatOverlay() {
    final double bottomPadding = 80;

    return Positioned(
      bottom: bottomPadding,
      left: 0,
      right: 0,
      child: AnimatedOpacity(
        opacity: _showOverlay ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 300),
        child: Container(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.3),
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
                    final isSystem = message['isSystem'] ?? false;

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.0),
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: isSystem
                                ? Colors.black.withOpacity(0.5)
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
                                          color: Colors.yellow[200],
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
    );
  }

  /*
   * 显示日志底部弹窗
   */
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

  /*
   * 清除聊天消息
   */
  void _clearChatMessages() {
    if (!mounted) return;
    setState(() {
      _chatMessages.clear();
      _danmakuKey.currentState?.clearDanmakus();
    });
    _log('💬 聊天消息已清屏。');
  }

  /*
   * 显示观众列表底部弹窗
   */
  void _showViewerListBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.25,
          maxChildSize: 0.75,
          expand: false,
          builder:
              (BuildContext scrollContext, ScrollController scrollController) {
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
                      '在线观众',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                  Expanded(
                    child: _buildViewerList(),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /*
   * 构建观众列表
   */
  Widget _buildViewerList() {
    if (_viewerList.isEmpty) {
      return const Center(
          child: Text('暂无观众', style: TextStyle(color: Colors.white70)));
    }

    return ListView.builder(
      itemCount: _viewerList.length,
      itemBuilder: (context, index) {
        final viewer = _viewerList[index];
        final isBroadcaster = viewer['role'] == 'broadcaster';
        final isMe = viewer['id'] == _persistentId;

        String displayName = viewer['username'] ?? '未知用户';
        if (isMe) {
          displayName += ' (我)';
        }

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
          child: ListTile(
            title: Text(
              displayName,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text('ID: ${(viewer['id'] ?? '未知').substring(0, 8)}'),
            trailing: isBroadcaster
                ? Chip(
                    label: const Text('主播',
                        style: TextStyle(color: Colors.white, fontSize: 10)),
                    backgroundColor: Colors.red.shade600,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: EdgeInsets.zero,
                  )
                : Chip(
                    label: const Text('观众',
                        style: TextStyle(color: Colors.white, fontSize: 10)),
                    backgroundColor: Colors.blue.shade600,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: EdgeInsets.zero,
                  ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
      },
      behavior: HitTestBehavior.translucent,
      child: PopScope(
        canPop: true,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              Container(
                  color: Colors.white,
                  width: double.infinity,
                  height: double.infinity),
              _broadcasterId != null
                  ? Positioned.fill(
                      child: GestureDetector(
                        onTap: () {
                          FocusScope.of(context).unfocus();
                          setState(() {
                            _showOverlay = !_showOverlay;
                          });
                        },
                        onDoubleTap: () {
                          _sendLike();
                          _showGiftAnimation(_username, '点赞 👍');
                        },
                        child: Container(
                          color: Colors.black,
                          child: Stack(
                            children: [
                              Center(
                                child: SizedBox(
                                  width: MediaQuery.of(context).size.width,
                                  height: MediaQuery.of(context).size.height,
                                  child: RTCVideoView(
                                    _remoteRenderer,
                                    objectFit: RTCVideoViewObjectFit
                                        .RTCVideoViewObjectFitCover,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : _buildRoomListOrStatus(),
              ..._animationWidgets,
              if (_isBroadcasterReconnecting)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withOpacity(0.6),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: Colors.white),
                          const SizedBox(height: 20),
                          const Text(
                            '主播网络不稳定，正在尝试重连...',
                            style: TextStyle(color: Colors.white, fontSize: 16.0),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_isRoomClosed)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withOpacity(0.8),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.videocam_off,
                              color: Colors.white, size: 64),
                          const SizedBox(height: 20),
                          const Text(
                            '直播间已关闭',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 20.0,
                                fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            '两秒后退出观众页面',
                            style: TextStyle(color: Colors.white70, fontSize: 14.0),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_showDanmaku) DanmakuOverlay(key: _danmakuKey),
              if (_broadcasterId != null) ...[
                _buildTopOverlay(),
                _buildChatOverlay(),
                _buildLikeGiftButtonsOverlay(),
                Positioned(
                  bottom: MediaQuery.of(context).viewInsets.bottom,
                  left: 0,
                  right: 0,
                  child: AnimatedOpacity(
                    opacity: _showOverlay ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 300),
                    child: _buildBottomChatAndInteractionArea(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /*
   * 构建房间列表或状态显示
   */
  Widget _buildRoomListOrStatus() {
    return Stack(
      children: [
        Center(
          child: _isFetchingRooms
              ? const CircularProgressIndicator(color: Colors.blue)
              : _availableRooms.isNotEmpty
                  ? ListView.builder(
                      padding: EdgeInsets.only(
                          top: MediaQuery.of(context).padding.top + 60,
                          bottom: 20),
                      itemCount: _availableRooms.length,
                      itemBuilder: (context, index) {
                        final room = _availableRooms[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 16.0, vertical: 8.0),
                          elevation: 4,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12.0)),
                          child: ListTile(
                            leading: Icon(
                                (room['isPasswordProtected'] ?? false)
                                    ? Icons.lock
                                    : Icons.live_tv,
                                color: Colors.blueAccent),
                            title: Text(room['name'] ?? '未命名房间'),
                            subtitle: Text(
                                '主播: ${room['broadcasterName'] ?? '未知'} | 观众: ${room['viewerCount'] ?? 0}'),
                            trailing: _selectedRoomId == room['id'] &&
                                    _peerConnection == null
                                ? const CircularProgressIndicator()
                                : ElevatedButton(
                                    onPressed: () => _showPasswordDialogAndJoin(
                                        room['id'],
                                        (room['isPasswordProtected'] ?? false)),
                                    child: const Text('加入'),
                                  ),
                          ),
                        );
                      },
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _connectionStatusMessage.isEmpty
                              ? '暂无直播房间，请等待...'
                              : _connectionStatusMessage,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: Colors.black,
                                fontWeight: FontWeight.bold,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        if (!_isAttemptingSignalingReconnect &&
                            _signalingReconnectAttempts >=
                                _maxSignalingReconnectAttempts)
                          Padding(
                            padding: const EdgeInsets.only(top: 20.0),
                            child: ElevatedButton(
                              onPressed: _connectToSignalingServer,
                              child: const Text('重新连接信令服务器'),
                            ),
                          ),
                      ],
                    ),
        ),
        // 将返回按钮放在最后，确保在最顶层
        Positioned(
          top: MediaQuery.of(context).padding.top + 10,
          left: 10,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.3),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new,
                  color: Colors.white, size: 20),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ],
    );
  }
}
