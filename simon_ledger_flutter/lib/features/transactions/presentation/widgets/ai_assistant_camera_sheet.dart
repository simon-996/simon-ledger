import 'package:flutter/material.dart';

import '../../../../core/services/ai_receipt_image.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_sheets.dart';

/// Bottom sheet offering the two receipt image sources used by the AI entry
/// capsule. The caller owns disclosure confirmation, capture and recognition.
class AiAssistantCameraSheet extends StatelessWidget {
  const AiAssistantCameraSheet({super.key, required this.onSourceSelected});

  final ValueChanged<AiReceiptImageSource> onSourceSelected;

  @override
  Widget build(BuildContext context) {
    return AppSheetScaffold(
      title: '识别小票',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton.secondary(
            buttonKey: const ValueKey('ai-capsule-receipt-camera'),
            icon: Icons.photo_camera_outlined,
            label: '拍照',
            onPressed: () => onSourceSelected(AiReceiptImageSource.camera),
          ),
          const SizedBox(height: AppSpace.sm),
          AppButton.secondary(
            buttonKey: const ValueKey('ai-capsule-receipt-gallery'),
            icon: Icons.photo_library_outlined,
            label: '相册选图',
            onPressed: () => onSourceSelected(AiReceiptImageSource.gallery),
          ),
        ],
      ),
    );
  }
}
