import 'package:flutter/widgets.dart';

/// Three rising bars with swept tops: rows of numbers gathered into their
/// essence. Drawn on a 1024 square; `tool/make_icons_test.dart` renders the
/// app icons from it.
Path saarankMarkPath() => Path()
  ..moveTo(234, 610)
  ..cubicTo(300, 606, 360, 580, 404, 540)
  ..lineTo(404, 812)
  ..lineTo(234, 812)
  ..close()
  ..moveTo(427, 440)
  ..cubicTo(493, 436, 553, 410, 597, 370)
  ..lineTo(597, 812)
  ..lineTo(427, 812)
  ..close()
  ..moveTo(620, 270)
  ..cubicTo(686, 266, 746, 240, 790, 200)
  ..lineTo(790, 812)
  ..lineTo(620, 812)
  ..close();

/// Paints the mark [height] tall in the middle of a [canvasSize] square.
void paintSaarankMark(
  Canvas canvas,
  double canvasSize,
  double height,
  Color color,
) {
  final bounds = saarankMarkPath().getBounds();
  canvas
    ..save()
    ..translate(canvasSize / 2, canvasSize / 2)
    ..scale(height / bounds.height)
    ..translate(-bounds.center.dx, -bounds.center.dy)
    ..drawPath(saarankMarkPath(), Paint()..color = color)
    ..restore();
}

/// The mark beside the app's name. Decorative: the name says it.
class SaarankMark extends StatelessWidget {
  const SaarankMark({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Painter(color));
}

class _Painter extends CustomPainter {
  const _Painter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      paintSaarankMark(canvas, size.width, size.width * .92, color);

  @override
  bool shouldRepaint(_Painter old) => old.color != color;
}
