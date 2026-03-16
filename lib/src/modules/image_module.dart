/// 该文件定义了 AppBridge 的图像模块 [ImageModule]。
/// 此模块提供了 H5 页面与原生应用交互的图像选择和拍照功能，
/// 允许 H5 页面从设备的相册中选择图片，或通过相机拍摄新照片。
/// 它利用 `image_picker` 插件实现这些功能，并处理相关的权限和错误。
library;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';

import '../models/bridge_response.dart';
import 'base_module.dart';

/*
 * 图像模块实现
 */
class ImageModule extends BaseModule {
  // 图像选择器实例
  final ImagePicker _picker = ImagePicker();

  @override
  Future<BridgeResponse> handleMethod(
      String action, Map<String, dynamic> params,
      [BuildContext? context]) async {
    switch (action) {
      case 'pickImageFromGallery':
        return await _pickImageFromGallery(params);
      case 'takePhotoFromCamera':
        return await _takePhotoFromCamera(params);
      default:
        return BridgeResponse.error(-1, '未知操作: $action');
    }
  }

  @override
  List<String> getAvailableActions() {
    return [
      'image.pickImageFromGallery',
      'image.takePhotoFromCamera',
    ];
  }

  /*
   * 从相册选择图片
   */
  Future<BridgeResponse> _pickImageFromGallery(Map<String, dynamic> params) async {
    try {
      const ImageSource source = ImageSource.gallery;
      final double? maxWidth = (params['maxWidth'] as num?)?.toDouble();
      final double? maxHeight = (params['maxHeight'] as num?)?.toDouble();
      final int? imageQuality = params['imageQuality'] as int?;

      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        imageQuality: imageQuality,
      );

      if (pickedFile != null) {
        return BridgeResponse.success({
          'path': pickedFile.path,
          'name': pickedFile.name,
          'mimeType': pickedFile.mimeType,
          'size': await pickedFile.length(),
        });
      } else {
        return BridgeResponse.error(1, '用户取消了图片选择。');
      }
    } on PlatformException catch (e) {
      if (e.code == 'photo_access_denied' || e.code == 'camera_access_denied') {
        return BridgeResponse.error(
            2, '权限被拒绝: 请授予照片/相机访问权限。');
      }
      return BridgeResponse.error(-1, '选择图片失败: ${e.message}');
    } catch (e) {
      return BridgeResponse.error(-1, '选择图片失败: $e');
    }
  }

  /*
   * 从相机拍照
   */
  Future<BridgeResponse> _takePhotoFromCamera(Map<String, dynamic> params) async {
    try {
      const ImageSource source = ImageSource.camera;
      final double? maxWidth = (params['maxWidth'] as num?)?.toDouble();
      final double? maxHeight = (params['maxHeight'] as num?)?.toDouble();
      final int? imageQuality = params['imageQuality'] as int?;

      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        imageQuality: imageQuality,
      );

      if (pickedFile != null) {
        return BridgeResponse.success({
          'path': pickedFile.path,
          'name': pickedFile.name,
          'mimeType': pickedFile.mimeType,
          'size': await pickedFile.length(),
        });
      } else {
        return BridgeResponse.error(1, '用户取消了拍照。');
      }
    } on PlatformException catch (e) {
      if (e.code == 'camera_access_denied' || e.code == 'photo_access_denied') {
        return BridgeResponse.error(
            2, '权限被拒绝: 请授予相机/照片访问权限。');
      }
      return BridgeResponse.error(-1, '拍照失败: ${e.message}');
    } catch (e) {
      return BridgeResponse.error(-1, '拍照失败: $e');
    }
  }
}
