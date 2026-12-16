import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

const _pixelRatio = 3.0;

/// The tallest card the capture lays out, far above any real one.
const _maxHeight = 10000.0;

/// Draws [card] [width] wide, in a tree of its own that never reaches the
/// screen, and returns it as a PNG. The photos at [images] load first, so the
/// picture never shows an empty disc. Null when [context] went away meanwhile.
Future<Uint8List?> captureOffscreen(
  BuildContext context, {
  required Widget card,
  required double width,
  Iterable<Uri> images = const [],
}) async {
  await Future.wait([
    for (final url in images)
      precacheImage(NetworkImage(url.toString()), context),
  ]);
  if (!context.mounted) return null;

  final boundary = RenderRepaintBoundary();
  final constraints = BoxConstraints(
    minWidth: width,
    maxWidth: width,
    maxHeight: _maxHeight,
  );
  final renderView = RenderView(
    view: View.of(context),
    configuration: ViewConfiguration(
      logicalConstraints: constraints,
      physicalConstraints: constraints,
    ),
    child: boundary,
  );
  final pipeline = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();

  final buildOwner = BuildOwner(focusManager: FocusManager());
  final tree = Directionality(
    textDirection: Directionality.of(context),
    child: MediaQuery(
      data: MediaQuery.of(context),
      child: InheritedTheme.captureAll(context, card),
    ),
  );
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: tree,
  ).attachToRenderTree(buildOwner);
  try {
    // The second pass draws the photos, which the cache hands over at once.
    buildOwner
      ..buildScope(root)
      ..buildScope(root)
      ..finalizeTree();
    pipeline
      ..flushLayout()
      ..flushCompositingBits()
      ..flushPaint();
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes?.buffer.asUint8List();
  } finally {
    // An empty widget only marks the tree dirty: the rebuild takes the card
    // down, so that its states and images are let go.
    RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
    ).attachToRenderTree(buildOwner, root);
    buildOwner
      ..buildScope(root)
      ..finalizeTree();
  }
}
