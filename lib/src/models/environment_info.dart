/// 该文件定义了环境信息数据模型 [EnvironmentInfo]。
/// 此模型用于封装应用程序运行时的各种环境相关信息，
/// 包括应用所处环境（如开发/生产）、渠道、地区、语言、网络状态，
/// 以及调试模式、是否为模拟器等，以供 AppBridge 内部使用或传递给 H5 页面。
class EnvironmentInfo {
  // 环境
  final String env;
  // 渠道
  final String channel;
  // 地区
  final String region;
  // 语言
  final String lang;
  // 时区
  final String timezone;
  // 网络类型
  final String networkType;
  // 是否为调试模式
  final bool isDebug;
  // 是否为模拟器
  final bool isEmulator;
  // 构建类型
  final String buildType;
  // 提交哈希
  final String? commitHash;
  // 特性标志
  final List<String>? featureFlags;
  // 应用 ID
  final String appId;
  // 是否在前台
  final bool foreground;
  // 是否为省电模式
  final bool powerSave;
  // 是否启用 VPN
  final bool vpnEnabled;
  // 网络是否受限
  final bool networkRestricted;

  /*
   * EnvironmentInfo 构造函数
   */
  EnvironmentInfo({
    required this.env,
    required this.channel,
    required this.region,
    required this.lang,
    required this.timezone,
    required this.networkType,
    required this.isDebug,
    required this.isEmulator,
    required this.buildType,
    this.commitHash,
    this.featureFlags,
    required this.appId,
    required this.foreground,
    required this.powerSave,
    required this.vpnEnabled,
    required this.networkRestricted,
  });

  /*
   * 转换为 JSON
   */
  Map<String, dynamic> toJson() {
    return {
      'env': env,
      'channel': channel,
      'region': region,
      'lang': lang,
      'timezone': timezone,
      'networkType': networkType,
      'isDebug': isDebug,
      'isEmulator': isEmulator,
      'buildType': buildType,
      if (commitHash != null) 'commitHash': commitHash,
      if (featureFlags != null) 'featureFlags': featureFlags,
      'appId': appId,
      'foreground': foreground,
      'powerSave': powerSave,
      'vpnEnabled': vpnEnabled,
      'networkRestricted': networkRestricted,
    };
  }
}
