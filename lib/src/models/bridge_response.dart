/// 该文件定义了 AppBridge 统一的响应模型 [BridgeResponse]。
/// 在 AppBridge 框架中，所有从原生或 Flutter 端返回给 H5 的数据都应遵循此格式，
/// 包含状态码 (code)、响应数据 (data) 和可选的响应消息 (msg)，
/// 以确保 H5 端能够统一处理不同操作的结果。
class BridgeResponse {
  // 响应码
  final int code;
  // 响应数据
  final dynamic data;
  // 响应消息
  final String? msg;

  /*
   * BridgeResponse 构造函数
   */
  BridgeResponse({
    required this.code,
    this.data,
    this.msg,
  });

  /*
   * 成功响应
   */
  static BridgeResponse success([dynamic data]) {
    return BridgeResponse(code: 0, data: data);
  }

  /*
   * 错误响应
   */
  static BridgeResponse error(int code, [String? msg, dynamic data]) {
    return BridgeResponse(code: code, msg: msg, data: data);
  }

  /*
   * 转换为JSON
   */
  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'data': data,
      if (msg != null) 'msg': msg,
    };
  }

  /*
   * 从JSON创建
   */
  factory BridgeResponse.fromJson(Map<String, dynamic> json) {
    return BridgeResponse(
      code: json['code'] ?? -1,
      data: json['data'],
      msg: json['msg'],
    );
  }

  // 是否成功
  bool get isSuccess => code == 0;

  @override
  String toString() {
    return 'BridgeResponse(code: $code, data: $data, msg: $msg)';
  }
}
