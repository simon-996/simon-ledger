import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Renders a widget taller than the device viewport into a PNG.
///
/// `ScreenshotController.captureFromLongWidget` builds its temporary render
/// view with the screen height as a hard limit, so long ledger exports lose
/// their last rows and footer. This helper lays the widget out with an
/// unbounded height and captures the repaint boundary at its natural size.
class LongImageCapture {
  const LongImageCapture._();

  static Future<Uint8List> capture(
    BuildContext context,
    Widget widget, {
    required double width,
    double pixelRatio = 2,
  }) async {
    final repaintBoundary = RenderRepaintBoundary();
    final root = _UnboundedWidthBox(width: width, child: repaintBoundary);
    final pipelineOwner = PipelineOwner();
    final buildOwner = BuildOwner(focusManager: FocusManager());
    final view = View.of(context);

    final renderView = RenderView(
      view: view,
      child: root,
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints(maxWidth: width, maxHeight: 10000),
        devicePixelRatio: pixelRatio,
      ),
    );
    pipelineOwner.rootNode = renderView;
    renderView.prepareInitialFrame();

    final child = InheritedTheme.captureAll(
      context,
      MediaQuery(
        data: MediaQuery.of(context),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: Directionality(
            textDirection: Directionality.of(context),
            child: widget,
          ),
        ),
      ),
    );

    final element = RenderObjectToWidgetAdapter<RenderBox>(
      container: repaintBoundary,
      debugShortDescription: 'long_image_capture',
      child: child,
    ).attachToRenderTree(buildOwner);

    try {
      buildOwner.buildScope(element);
      buildOwner.finalizeTree();
      pipelineOwner.flushLayout();
      pipelineOwner.flushCompositingBits();
      pipelineOwner.flushPaint();

      final image = await repaintBoundary.toImage(pixelRatio: pixelRatio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) {
        throw StateError('长图编码失败');
      }
      return data.buffer.asUint8List();
    } finally {
      element.update(
        RenderObjectToWidgetAdapter<RenderBox>(container: repaintBoundary),
      );
      buildOwner.finalizeTree();
    }
  }
}

class _UnboundedWidthBox extends RenderProxyBox {
  _UnboundedWidthBox({required this.width, RenderBox? child}) : super(child);

  final double width;

  @override
  void performLayout() {
    assert(child != null);
    child!.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    size = Size(width, child!.size.height);
  }
}
