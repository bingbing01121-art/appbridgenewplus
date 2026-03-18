/// 该文件定义了版本信息数据模型 [VersionInfo]。
/// 此模型用于封装应用程序自身的版本（如 AppBridge 版本、应用版本号、构建号），
/// 以及运行所在平台的版本信息（如操作系统版本、设备型号等），
/// 以便 H5 页面可以获取到详细的客户端版本和环境信息。
class VersionInfo {
  // Bridge 版本
  final String bridgeVersion;
  // 应用 ID
  final String appId;
  // 应用名称
  final String appName;
  // 包名
  final String packageName;
  // 应用版本
  final String appVersion;
  // 构建号
  final String buildNumber;
  // 平台
  final String platform;
  // 系统类型
  final String systemType;
  // 系统版本
  final String osVersion;
  // 制造商
  final String manufacturer;
  // 设备型号
  final String deviceModel;
  // 品牌
  final String brand;
  // SDK 版本
  final int? sdkInt;
  // 渠道
  final String channel;
  // 地区
  final String region;
  // 语言
  final String lang;
  // 是否为调试模式
  final bool isDebug;

  /*
   * VersionInfo 构造函数
   */
  VersionInfo({
    required this.bridgeVersion,
    required this.appId,
    required this.appName,
    required this.packageName,
    required this.appVersion,
    required this.buildNumber,
    required this.platform,
    required this.systemType,
    required this.osVersion,
    required this.manufacturer,
    required this.deviceModel,
    required this.brand,
    this.sdkInt,
    required this.channel,
    required this.region,
    required this.lang,
    required this.isDebug,
  });

  /*
   * 转换为 JSON
   */
  Map<String, dynamic> toJson() {
    return {
      'bridgeVersion': bridgeVersion,
      'appId': appId,
      'appName': appName,
      'packageName': packageName,
      'appVersion': appVersion,
      'buildNumber': buildNumber,
      'platform': platform,
      'systemType': systemType,
      'osVersion': osVersion,
      'manufacturer': manufacturer,
      'deviceModel': deviceModel,
      'brand': brand,
      'sdkInt': sdkInt,
      'channel': channel,
      'region': region,
      'lang': lang,
      'isDebug': isDebug,
    };
  }
}
