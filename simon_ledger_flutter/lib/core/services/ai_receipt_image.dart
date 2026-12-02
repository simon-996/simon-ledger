import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';

enum AiReceiptImageSource { camera, gallery }

/// Receipt images are read into memory only. They are never cached by the app.
abstract class AiReceiptImagePicker {
  Future<Uint8List?> pick(AiReceiptImageSource source);
}

class PlatformAiReceiptImagePicker implements AiReceiptImagePicker {
  PlatformAiReceiptImagePicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<Uint8List?> pick(AiReceiptImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source == AiReceiptImageSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } on PlatformException catch (error) {
      throw AiReceiptImageException(
        error.code == 'camera_access_denied'
            ? '未获得相机权限，可从相册选择小票'
            : '无法读取图片，请重试',
      );
    }
  }
}

class AiReceiptImageException implements Exception {
  const AiReceiptImageException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Keeps the long edge at or below 1280 px and the JPEG body at or below 1 MB.
Uint8List prepareAiReceiptImage(Uint8List bytes) {
  const maxEdge = 1280;
  const maxBytes = 1_000_000;
  final decoded = image.decodeImage(bytes);
  if (decoded == null) {
    throw const AiReceiptImageException('图片格式不支持，请选择 JPG 或 PNG');
  }
  var current = decoded;
  if (math.max(current.width, current.height) > maxEdge) {
    current = image.copyResize(
      current,
      width: current.width >= current.height ? maxEdge : null,
      height: current.height > current.width ? maxEdge : null,
      interpolation: image.Interpolation.average,
    );
  }
  var encoded = image.encodeJpg(current, quality: 82);
  var quality = 82;
  while (encoded.length > maxBytes && quality > 30) {
    quality -= 8;
    encoded = image.encodeJpg(current, quality: quality);
  }
  while (encoded.length > maxBytes && math.max(current.width, current.height) > 640) {
    current = image.copyResize(
      current,
      width: math.max(1, (current.width * 0.8).round()),
      height: math.max(1, (current.height * 0.8).round()),
      interpolation: image.Interpolation.average,
    );
    encoded = image.encodeJpg(current, quality: 72);
  }
  if (encoded.length > maxBytes) {
    throw const AiReceiptImageException('图片压缩后仍超过 1 MB，请换一张更小的图片');
  }
  return encoded;
}
