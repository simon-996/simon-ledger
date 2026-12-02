import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:simon_ledger_flutter/core/services/ai_receipt_image.dart';

void main() {
  test('receipt compression keeps the long edge at 1280 and below 1 MB', () {
    final source = image.Image(width: 2400, height: 1600);
    for (var y = 0; y < source.height; y += 4) {
      for (var x = 0; x < source.width; x += 4) {
        source.setPixelRgb(x, y, 20, 24, 36);
      }
    }
    final bytes = Uint8List.fromList(image.encodeJpg(source, quality: 95));

    final prepared = prepareAiReceiptImage(bytes);
    final decoded = image.decodeJpg(prepared);

    expect(decoded, isNotNull);
    expect(decoded!.width, lessThanOrEqualTo(1280));
    expect(decoded.height, lessThanOrEqualTo(1280));
    expect(prepared.length, lessThanOrEqualTo(1000000));
  });

  test('non-image bytes are rejected with a readable message', () {
    expect(
      () => prepareAiReceiptImage(Uint8List.fromList([1, 2, 3, 4])),
      throwsA(
        isA<AiReceiptImageException>().having(
          (error) => error.message,
          'message',
          contains('图片格式不支持'),
        ),
      ),
    );
  });
}
