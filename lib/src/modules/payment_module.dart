/// 该文件定义了 AppBridge 的支付模块 [PaymentModule]。
/// 此模块提供了 H5 页面与原生应用交互的支付功能，
/// 允许 H5 页面发起支付请求，并处理支付类型和产品 ID。
/// 它通过调用 `AppbridgenewPlatform.instance` 提供的方法来与原生平台进行通信。
library;

import 'base_module.dart';
import '../models/bridge_response.dart';
import '../../appbridgenewplus_platform_interface.dart';
import 'package:flutter/material.dart';

/*
 * 支付模块实现
 */
class PaymentModule extends BaseModule {
  /*
   * PaymentModule 构造函数
   */
  PaymentModule();

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'pay':
        return await _pay(params);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'payment.pay',
    ];
  }

  /*
   * 支付
   */
  Future<BridgeResponse> _pay(Map<String, dynamic> params) async {
    try {
      final productId = params['productId'] as String?;
      final payType = params['payType'] as String?;
      final paymentDetails = Map<String, dynamic>.from(params);

      if (productId == null || payType == null) {
        return BridgeResponse.error(400, '需要 productId 和 payType');
      }

      final Map<String, dynamic> result = await AppbridgenewPlatform.instance
          .makePayment(productId, payType, paymentDetails);

      return BridgeResponse.success(result);
    } catch (e) {
      return BridgeResponse.error(-1, e.toString());
    }
  }
}
