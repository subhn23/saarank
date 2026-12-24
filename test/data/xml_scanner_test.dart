import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/import/xml_scanner.dart';

void main() {
  const xml =
      '<?xml version="1.0"?><!-- c > --><x:a r:id="r&amp;1" t=\'a>b\'>'
      '<b/>x &lt; &#x915;<![CDATA[<raw>]]></x:a>';

  String describe(XmlToken t) => switch (t) {
    XmlStart() =>
      '+${t.name}${t.isSelfClosing ? '/' : ''}'
          ' ${t.attribute('r:id')} ${t.attribute('t')} ${t.attribute('id')}',
    XmlEnd() => '-${t.name}',
    XmlText() => t.value,
  };

  test('tokens are the same however the text is split', () {
    for (var size = 1; size <= xml.length; size++) {
      final scanner = XmlScanner();
      final tokens = [
        for (var i = 0; i < xml.length; i += size)
          ...scanner.add(xml.substring(i, (i + size).clamp(0, xml.length))),
      ];
      expect(tokens.map(describe), [
        '+a r&1 a>b null',
        '+b/ null null null',
        'x < क',
        '<raw>',
        '-a',
      ], reason: 'chunk size $size');
    }
  });
}
