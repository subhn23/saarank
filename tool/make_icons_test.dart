// Regenerates the app icons: flutter test tool/make_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/app/saarank_mark.dart';
import 'package:sutra_ui/sutra_ui.dart';

const white = Color(0xFFFFFFFF);

Future<void> png(
  String path,
  int size,
  void Function(Canvas, double) draw,
) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec)..scale(size / 1024);
  draw(canvas, 1024);
  final image = await rec.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  testWidgets('write icons', (t) async {
    await t.runAsync(() async {
      const densities = {
        'mdpi': 1.0,
        'hdpi': 1.5,
        'xhdpi': 2.0,
        'xxhdpi': 3.0,
        'xxxhdpi': 4.0,
      };
      for (final MapEntry(:key, :value) in densities.entries) {
        final dir = 'android/app/src/main/res/mipmap-$key';
        await png('$dir/ic_launcher.png', (48 * value).round(), (c, w) {
          c.drawCircle(
            Offset(w / 2, w / 2),
            w * .46,
            Paint()..color = SuAccents.cobalt.seed,
          );
          paintSaarankMark(c, w, 480, white);
        });
        // Android 8+: the launcher masks and colours the background itself.
        await png(
          '$dir/ic_launcher_foreground.png',
          (108 * value).round(),
          // Inside the 66/108 safe circle the launcher never cuts.
          (c, w) => paintSaarankMark(c, w, 420, white),
        );
      }
    });
  });
}
