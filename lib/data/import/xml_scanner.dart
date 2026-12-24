/// A small streaming XML tokenizer for the parts of an .xlsx file. A general
/// XML library was several times slower on large sheets.
sealed class XmlToken {
  const XmlToken();
}

class XmlStart extends XmlToken {
  const XmlStart(this.name, this._source, this.isSelfClosing);

  /// Element name without its namespace prefix.
  final String name;
  final String _source;
  final bool isSelfClosing;

  /// The value of the attribute called exactly [key], or null.
  String? attribute(String key) {
    var at = 0;
    while (true) {
      final i = _source.indexOf(key, at);
      if (i < 0) return null;
      at = i + key.length;
      if (i == 0 || !_isSpace(_source.codeUnitAt(i - 1))) continue;
      var j = at;
      while (j < _source.length && _isSpace(_source.codeUnitAt(j))) {
        j++;
      }
      if (j >= _source.length || _source[j] != '=') continue;
      j++;
      while (j < _source.length && _isSpace(_source.codeUnitAt(j))) {
        j++;
      }
      if (j >= _source.length) return null;
      final end = _source.indexOf(_source[j], j + 1);
      return end < 0 ? null : decodeEntities(_source.substring(j + 1, end));
    }
  }
}

class XmlEnd extends XmlToken {
  const XmlEnd(this.name);
  final String name;
}

class XmlText extends XmlToken {
  const XmlText(this.value);
  final String value;
}

bool _isSpace(int c) => c == 32 || c == 9 || c == 10 || c == 13;

final _entity = RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);');

String decodeEntities(String s) {
  if (!s.contains('&')) return s;
  return s.replaceAllMapped(_entity, (m) {
    final e = m[1]!;
    final code = switch (e) {
      'amp' => 38,
      'lt' => 60,
      'gt' => 62,
      'quot' => 34,
      'apos' => 39,
      _ when e.startsWith('#x') => int.parse(e.substring(2), radix: 16),
      _ => int.parse(e.substring(1)),
    };
    return code > 0x10FFFF ? m[0]! : String.fromCharCode(code);
  });
}

String _localName(String s, int from, int to) {
  final name = s.substring(from, to);
  return name.substring(name.indexOf(':') + 1);
}

/// Longest tag or text run accepted, so a broken file cannot fill memory.
const _maxPending = 4 << 20;

class XmlScanner {
  var _rest = '';

  /// Returns the tokens completed by [chunk].
  List<XmlToken> add(String chunk) {
    final s = _rest.isEmpty ? chunk : '$_rest$chunk';
    final tokens = <XmlToken>[];
    var at = 0;
    while (at < s.length) {
      final open = s.indexOf('<', at);
      if (open < 0) break;
      final end = _markupEnd(s, open);
      if (end < 0) break;
      if (open > at) {
        tokens.add(XmlText(decodeEntities(s.substring(at, open))));
      }
      _markup(s, open, end, tokens);
      at = end;
    }
    _rest = s.substring(at);
    if (_rest.length > _maxPending) {
      throw const FormatException('This Excel file is damaged or unsupported.');
    }
    return tokens;
  }

  /// Index just past the markup starting at [open], or -1 if incomplete.
  int _markupEnd(String s, int open) {
    int past(String close) {
      final i = s.indexOf(close, open + 2);
      return i < 0 ? -1 : i + close.length;
    }

    if (s.length - open < 9 && s.indexOf('>', open) < 0) return -1;
    if (s.startsWith('<!--', open)) return past('-->');
    if (s.startsWith('<![CDATA[', open)) return past(']]>');
    var quote = 0;
    for (var i = open + 1; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (quote != 0) {
        if (c == quote) quote = 0;
      } else if (c == 34 || c == 39) {
        quote = c;
      } else if (c == 62) {
        return i + 1;
      }
    }
    return -1;
  }

  void _markup(String s, int open, int end, List<XmlToken> tokens) {
    final first = s.codeUnitAt(open + 1);
    if (first == 63) return; // <?xml ...?>
    if (first == 33) {
      if (s.startsWith('<![CDATA[', open)) {
        tokens.add(XmlText(s.substring(open + 9, end - 3)));
      }
      return; // comments and declarations
    }
    final closing = first == 47;
    final selfClosing = !closing && s.codeUnitAt(end - 2) == 47;
    final from = open + (closing ? 2 : 1);
    final to = end - (selfClosing ? 2 : 1);
    var nameEnd = from;
    while (nameEnd < to && !_isSpace(s.codeUnitAt(nameEnd))) {
      nameEnd++;
    }
    final name = _localName(s, from, nameEnd);
    tokens.add(
      closing
          ? XmlEnd(name)
          : XmlStart(name, s.substring(nameEnd, to), selfClosing),
    );
  }
}
