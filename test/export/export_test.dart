import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/export/pdf.dart';
import 'package:saarank/export/render.dart';

Picture picture(int width, int height) =>
    (width: width, height: height, rgba: Uint8List(width * height * 4));

void main() {
  test('the PDF index points at its objects, and tall pictures get a page', () {
    final pdf = latin1.decode(
      buildPdf([picture(100, 100), picture(100, 100), picture(100, 400)]),
    );
    expect(pdf, startsWith('%PDF-1.4'));
    expect(pdf, endsWith('%%EOF\n'));
    expect('/Type /Page '.allMatches(pdf).length, 3);
    final xref = int.parse(
      RegExp(r'startxref\n(\d+)').firstMatch(pdf)!.group(1)!,
    );
    expect(pdf.substring(xref), startsWith('xref'));
    final offsets = RegExp(r'(\d{10}) 00000 n ')
        .allMatches(pdf)
        .map((m) => int.parse(m.group(1)!))
        .toList();
    for (final (i, at) in offsets.indexed) {
      expect(pdf.substring(at), startsWith('${i + 1} 0 obj'));
    }
  });

  testWidgets('tiles become one picture and a PDF', (t) async {
    final keys = [GlobalKey(), GlobalKey()];
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            for (final key in keys)
              RepaintBoundary(
                key: key,
                child: const SizedBox(width: 100, height: 40, child: Text('क')),
              ),
          ],
        ),
      ),
    );
    await t.runAsync(() async {
      final png = await exportPng(keys, const Color(0xFFFFFFFF));
      final image = await decodeImageFromList(png);
      // Two tiles at twice the size, with a margin round each.
      expect((image.width, image.height), (248, 232));
      expect(latin1.decode(await exportPdf(keys)), startsWith('%PDF'));
    });
  });
}
