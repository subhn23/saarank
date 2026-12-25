import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'pdf.dart';

/// Sharp enough to print, small enough for a 3 GB phone.
const _ratio = 2.0;
const _gap = 24;

Future<List<ui.Image>> _capture(List<GlobalKey> tiles) async => [
  for (final key in tiles)
    await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
        .toImage(pixelRatio: _ratio),
];

/// The tiles as drawn on screen, one below another, on [background].
Future<Uint8List> exportPng(List<GlobalKey> tiles, Color background) async {
  final images = await _capture(tiles);
  final width = images.fold(0, (w, i) => math.max(w, i.width)) + 2 * _gap;
  final height = images.fold(_gap, (h, i) => h + i.height + _gap);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(background, BlendMode.src);
  var top = _gap.toDouble();
  for (final image in images) {
    canvas.drawImage(image, Offset(_gap.toDouble(), top), Paint());
    top += image.height + _gap;
  }
  final picture = recorder.endRecording();
  final whole = await picture.toImage(width, height);
  final png = await whole.toByteData(format: ui.ImageByteFormat.png);
  for (final image in [...images, whole]) {
    image.dispose();
  }
  picture.dispose();
  return png!.buffer.asUint8List();
}

Future<Uint8List> exportPdf(List<GlobalKey> tiles) async {
  final pictures = <Picture>[];
  for (final image in await _capture(tiles)) {
    final bytes = await image.toByteData();
    pictures.add((
      width: image.width,
      height: image.height,
      rgba: bytes!.buffer.asUint8List(),
    ));
    image.dispose();
  }
  return compute(buildPdf, pictures);
}
