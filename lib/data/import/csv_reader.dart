import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

enum TextEncoding { utf8, utf16le, utf16be, latin1 }

/// Longest single field accepted. Stops an unclosed quote from pulling a whole
/// file into memory.
const maxFieldLength = 1 << 20;

/// Splits delimited text into rows. Text can arrive in chunks of any size.
class CsvParser {
  CsvParser(String delimiter) : _delimiter = delimiter.codeUnitAt(0);

  final int _delimiter;
  static const _quote = 34, _cr = 13, _lf = 10;

  final _field = StringBuffer();
  var _row = <String>[];
  var _quoted = false; // inside a quoted field
  var _quoteSeen = false; // saw a quote inside a quoted field
  var _skipLf = false;

  Iterable<List<String>> add(String chunk) {
    final rows = <List<String>>[];
    for (var i = 0; i < chunk.length; i++) {
      final c = chunk.codeUnitAt(i);
      if (_skipLf) {
        _skipLf = false;
        if (c == _lf) continue;
      }
      if (_quoted) {
        if (_quoteSeen) {
          _quoteSeen = false;
          if (c == _quote) {
            _write(c); // "" is a literal quote
            continue;
          }
          _quoted = false; // the field closed; handle c below
        } else {
          if (c == _quote) {
            _quoteSeen = true;
          } else {
            _write(c);
          }
          continue;
        }
      }
      if (c == _quote && _field.isEmpty) {
        _quoted = true;
      } else if (c == _delimiter) {
        _endField();
      } else if (c == _cr || c == _lf) {
        _skipLf = c == _cr;
        _endRow(rows);
      } else {
        _write(c);
      }
    }
    return rows;
  }

  /// Returns the last row if the text did not end with a newline.
  Iterable<List<String>> close() {
    if (_quoted && !_quoteSeen) {
      throw const FormatException('A quoted value is never closed.');
    }
    final rows = <List<String>>[];
    _endRow(rows);
    _quoted = _quoteSeen = false;
    return rows;
  }

  void _write(int c) {
    if (_field.length >= maxFieldLength) {
      throw const FormatException(
        'A value is too long. Check the file for an unclosed quote.',
      );
    }
    _field.writeCharCode(c);
  }

  void _endField() {
    _row.add(_field.toString());
    _field.clear();
  }

  void _endRow(List<List<String>> rows) {
    _endField();
    if (_row.length > 1 || _row.first.trim().isNotEmpty) rows.add(_row);
    _row = <String>[];
  }
}

/// Picks the separator that occurs most often in the header line.
String detectDelimiter(String sample) {
  final counts = {',': 0, ';': 0, '\t': 0, '|': 0};
  var quoted = false;
  for (var i = 0; i < sample.length; i++) {
    final c = sample[i];
    if (c == '"') quoted = !quoted;
    if (quoted) continue;
    if (c == '\n' || c == '\r') break;
    if (counts.containsKey(c)) counts[c] = counts[c]! + 1;
  }
  var best = ',';
  for (final e in counts.entries) {
    if (e.value > counts[best]!) best = e.key;
  }
  return best;
}

/// Reads the whole file once to choose an encoding.
Future<TextEncoding> detectEncoding(File file) async {
  final head = await file
      .openRead(0, 4)
      .fold<List<int>>([], (a, b) => a..addAll(b));
  if (head.length >= 2) {
    if (head[0] == 0x50 && head[1] == 0x4B) {
      throw const FormatException(
        'This looks like an Excel or zip file. Save it as CSV and try again.',
      );
    }
    if (head[0] == 0xFF && head[1] == 0xFE) return TextEncoding.utf16le;
    if (head[0] == 0xFE && head[1] == 0xFF) return TextEncoding.utf16be;
  }
  try {
    await file.openRead().transform(utf8.decoder).drain<void>();
    return TextEncoding.utf8;
  } on FormatException {
    return TextEncoding.latin1;
  }
}

Stream<String> decodeFile(File file, TextEncoding encoding) {
  switch (encoding) {
    case TextEncoding.utf8:
      return file.openRead().transform(utf8.decoder); // drops the BOM
    case TextEncoding.latin1:
      return file.openRead().transform(latin1.decoder);
    case TextEncoding.utf16le:
      return _utf16(file, Endian.little);
    case TextEncoding.utf16be:
      return _utf16(file, Endian.big);
  }
}

Stream<String> _utf16(File file, Endian endian) async* {
  var carry = <int>[];
  await for (final chunk in file.openRead(2)) {
    final bytes = Uint8List.fromList([...carry, ...chunk]);
    final even = bytes.length & ~1;
    final data = ByteData.sublistView(bytes);
    yield String.fromCharCodes([
      for (var i = 0; i < even; i += 2) data.getUint16(i, endian),
    ]);
    carry = bytes.sublist(even);
  }
}

Stream<List<String>> readCsv(
  File file,
  TextEncoding encoding,
  String delimiter,
) async* {
  final parser = CsvParser(delimiter);
  await for (final chunk in decodeFile(file, encoding)) {
    for (final row in parser.add(chunk)) {
      yield row;
    }
  }
  for (final row in parser.close()) {
    yield row;
  }
}
