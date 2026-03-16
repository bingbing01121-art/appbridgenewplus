/// 该文件定义了设备信息数据模型 [DeviceInfo]。
/// 此模型用于封装从原生平台获取的各种设备相关信息，
/// 包括操作系统、制造商、型号、屏幕参数、应用版本以及地域设置等，
/// 以供 AppBridge 内部使用或传递给 H5 页面。
class DeviceInfo {
  // 平台
  final String platform;
  // 系统类型
  final String systemType;
  // 系统版本
  final String osVersion;
  // 制造商
  final String manufacturer;
  // 品牌
  final String brand;
  // 型号
  final String model;
  // 应用 ID
  final String appId;
  // 包名
  final String packageName;
  // 应用版本
  final String appVersion;
  // 构建号
  final String buildNumber;
  // SDK 版本
  final int? sdkInt;
  // 屏幕宽度
  final int screenWidth;
  // 屏幕高度
  final int screenHeight;
  // 像素比
  final double pixelRatio;
  // DPI
  final int dpi;
  // 物理宽度
  final int physicalWidth;
  // 物理高度
  final int physicalHeight;
  // 区域设置
  final String locale;
  // 地区
  final String region;
  // 时区
  final String timezone;

  /*
   * DeviceInfo 构造函数
   */
  DeviceInfo({
    required this.platform,
    required this.systemType,
    required this.osVersion,
    required this.manufacturer,
    required this.brand,
    required this.model,
    required this.appId,
    required this.packageName,
    required this.appVersion,
    required this.buildNumber,
    this.sdkInt,
    required this.screenWidth,
    required this.screenHeight,
    required this.pixelRatio,
    required this.dpi,
    required this.physicalWidth,
    required this.physicalHeight,
    required this.locale,
    required this.region,
    required this.timezone,
  });

  /*
   * 转换为 JSON
   */
  Map<String, dynamic> toJson() {
    return {
      'platform': platform,
      'systemType': systemType,
      'osVersion': osVersion,
      'manufacturer': manufacturer,
      'brand': brand,
      'model': model,
      'appId': appId,
      'packageName': packageName,
      'appVersion': appVersion,
      'buildNumber': buildNumber,
      'sdkInt': sdkInt,
      'screenWidth': screenWidth,
      'screenHeight': screenHeight,
      'pixelRatio': pixelRatio,
      'dpi': dpi,
      'physicalWidth': physicalWidth,
      'physicalHeight': physicalHeight,
      'locale': locale,
      'region': region,
      'timezone': timezone,
    };
  }
}
