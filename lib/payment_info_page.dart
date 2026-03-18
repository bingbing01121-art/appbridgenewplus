/// 该文件定义了支付信息页面 [PaymentInfoPage]，
/// 用于展示支付结果的详细信息，包括订单号、商品 ID、支付类型和支付状态。
/// 这是一个简单的 StatelessWidget，旨在接收并显示这些支付相关数据。
library;

import 'package:flutter/material.dart';

/*
 * 支付信息页面
 */
class PaymentInfoPage extends StatelessWidget {
  // 订单号
  final String orderId;
  // 商品 ID
  final String productId;
  // 支付类型
  final String payType;
  // 支付状态
  final String status;

  /*
   * PaymentInfoPage 构造函数
   */
  const PaymentInfoPage({
    super.key,
    required this.orderId,
    required this.productId,
    required this.payType,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('支付详情'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '支付订单信息',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            _buildInfoRow('订单号:', orderId),
            _buildInfoRow('商品ID:', productId),
            _buildInfoRow('支付类型:', payType),
            _buildInfoRow('支付状态:', status),
            const SizedBox(height: 30),
            Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                child: const Text('返回'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /*
   * 构建信息行
   */
  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}
