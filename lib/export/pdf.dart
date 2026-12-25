import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// A picture as four bytes a pixel: red, green, blue, alpha.
typedef Picture = ({int width, int height, Uint8List rgba});

// A4, in points.
const _width = 595.0, _height = 842.0, _margin = 36.0, _gap = 12.0;

/// A PDF of [pictures] down A4 pages, none split across two. Charts go in as
/// pictures, so Hindi reads exactly as it does on screen.
Uint8List buildPdf(List<Picture> pictures) {
  const across = _width - 2 * _margin, down = _height - 2 * _margin;
  // One scale for all, so a small tile is not blown up to the page width.
  final widest = pictures.fold(1, (w, p) => math.max(w, p.width));

  final pages = <StringBuffer>[];
  final onPage = <List<int>>[];
  var top = 0.0;
  for (final (i, p) in pictures.indexed) {
    final scale = math.min(across / widest, down / p.height);
    final w = p.width * scale, h = p.height * scale;
    if (pages.isEmpty || top - h < _margin) {
      pages.add(StringBuffer());
      onPage.add([]);
      top = _height - _margin;
    }
    top -= h;
    pages.last.write(
      'q ${_n(w)} 0 0 ${_n(h)} ${_n(_margin)} ${_n(top)} cm /I$i Do Q\n',
    );
    onPage.last.add(i);
    top -= _gap;
  }

  // Objects: 1 catalog, 2 page list, then the pictures, then a page and its
  // drawing commands for each page.
  final firstPage = 3 + pictures.length;
  final out = BytesBuilder();
  final offsets = <int>[];
  void text(String s) => out.add(latin1.encode(s));
  void object(String dictionary, [List<int>? stream]) {
    offsets.add(out.length);
    text('${offsets.length} 0 obj\n');
    if (stream == null) {
      text('<< $dictionary >>\n');
    } else {
      text('<< $dictionary /Length ${stream.length} >>\nstream\n');
      out.add(stream);
      text('\nendstream\n');
    }
    text('endobj\n');
  }

  text('%PDF-1.4\n');
  object('/Type /Catalog /Pages 2 0 R');
  object(
    '/Type /Pages /Count ${pages.length} /Kids ['
    '${[for (var i = 0; i < pages.length; i++) '${firstPage + 2 * i} 0 R'].join(' ')}]',
  );
  for (final p in pictures) {
    final rgb = Uint8List(p.width * p.height * 3);
    for (var from = 0, to = 0; to < rgb.length; from += 4, to += 3) {
      rgb.setRange(to, to + 3, p.rgba, from);
    }
    object(
      '/Type /XObject /Subtype /Image /Width ${p.width} /Height ${p.height} '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode',
      zlib.encode(rgb),
    );
  }
  for (final (i, page) in pages.indexed) {
    final images = [for (final j in onPage[i]) '/I$j ${3 + j} 0 R'].join(' ');
    object(
      '/Type /Page /Parent 2 0 R /MediaBox [0 0 ${_n(_width)} ${_n(_height)}] '
      '/Resources << /XObject << $images >> >> '
      '/Contents ${firstPage + 2 * i + 1} 0 R',
    );
    object('', latin1.encode(page.toString()));
  }

  final xref = out.length;
  text('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    text('${'$o'.padLeft(10, '0')} 00000 n \n');
  }
  text(
    'trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return out.takeBytes();
}

String _n(double v) => v.toStringAsFixed(2);
