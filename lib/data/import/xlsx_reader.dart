import 'dart:io';

import 'xml_scanner.dart';
import 'zip_reader.dart';

class Sheet {
  const Sheet(this.name, this.entry);
  final String name;

  /// Path of the sheet inside the zip.
  final String entry;
}

/// Tokens of one part of the zip, in batches to keep stream overhead low.
Stream<List<XmlToken>> _tokens(ZipReader zip, String name) =>
    zip.text(name).map(XmlScanner().add);

/// Lists the sheets in workbook order, and whether dates count from 1904.
Future<({List<Sheet> sheets, bool date1904})> readWorkbook(File file) async {
  final zip = await ZipReader.open(file);
  if (!zip.has('xl/workbook.xml')) {
    throw const FormatException('This is not an Excel (.xlsx) file.');
  }
  final targets = <String, String>{};
  await for (final batch in _tokens(zip, 'xl/_rels/workbook.xml.rels')) {
    for (final e in batch) {
      if (e is XmlStart && e.name == 'Relationship') {
        var target = e.attribute('Target') ?? '';
        target = target.startsWith('/') ? target.substring(1) : 'xl/$target';
        targets[e.attribute('Id') ?? ''] = target;
      }
    }
  }
  final sheets = <Sheet>[];
  var date1904 = false;
  await for (final batch in _tokens(zip, 'xl/workbook.xml')) {
    for (final e in batch) {
      if (e is! XmlStart) continue;
      if (e.name == 'workbookPr') {
        final v = e.attribute('date1904');
        date1904 = v == '1' || v == 'true';
      } else if (e.name == 'sheet') {
        final entry = targets[e.attribute('r:id')];
        // Chart sheets have no rows.
        if (entry != null && entry.contains('worksheets/') && zip.has(entry)) {
          sheets.add(Sheet(e.attribute('name') ?? 'Sheet', entry));
        }
      }
    }
  }
  if (sheets.isEmpty) {
    throw const FormatException('The workbook has no sheets with data.');
  }
  return (sheets: sheets, date1904: date1904);
}

/// How a numeric cell is meant to be shown.
class _Style {
  const _Style({this.date = false, this.time = false, this.pad = 0});
  final bool date, time;

  /// Width for formats like 000000, which keep leading zeros.
  final int pad;
}

_Style _styleFor(int id, String? code) {
  if (code == null) {
    if ((id >= 14 && id <= 17) ||
        id == 22 ||
        (id >= 27 && id <= 36) ||
        (id >= 50 && id <= 58)) {
      return const _Style(date: true);
    }
    if ((id >= 18 && id <= 21) || (id >= 45 && id <= 47)) {
      return const _Style(time: true);
    }
    return const _Style();
  }
  // Drop quoted text, [conditions] and escaped characters before looking.
  final bare = code
      .replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.|_.|\*.'), '')
      .toLowerCase();
  if (bare.contains('y') || bare.contains('d')) return const _Style(date: true);
  if (bare.contains('h') || bare.contains('s')) return const _Style(time: true);
  if (RegExp(r'^0{2,}$').hasMatch(bare)) return _Style(pad: bare.length);
  return const _Style();
}

Future<List<_Style>> _readStyles(ZipReader zip) async {
  if (!zip.has('xl/styles.xml')) return const [];
  final codes = <int, String>{};
  final styles = <int>[];
  var inCellFormats = false;
  await for (final batch in _tokens(zip, 'xl/styles.xml')) {
    for (final e in batch) {
      if (e is XmlStart) {
        if (e.name == 'numFmt') {
          final id = int.tryParse(e.attribute('numFmtId') ?? '');
          if (id != null) codes[id] = e.attribute('formatCode') ?? '';
        } else if (e.name == 'cellXfs') {
          inCellFormats = !e.isSelfClosing;
        } else if (e.name == 'xf' && inCellFormats) {
          styles.add(int.tryParse(e.attribute('numFmtId') ?? '') ?? 0);
        }
      } else if (e is XmlEnd && e.name == 'cellXfs') {
        inCellFormats = false;
      }
    }
  }
  return [for (final id in styles) _styleFor(id, codes[id])];
}

Future<List<String>> _readSharedStrings(ZipReader zip) async {
  if (!zip.has('xl/sharedStrings.xml')) return const [];
  final strings = <String>[];
  final current = StringBuffer();
  var inText = false, phonetic = 0;
  await for (final batch in _tokens(zip, 'xl/sharedStrings.xml')) {
    for (final e in batch) {
      if (e is XmlStart) {
        if (e.name == 'si') {
          current.clear();
          if (e.isSelfClosing) strings.add('');
        } else if (e.name == 'rPh' && !e.isSelfClosing) {
          phonetic++;
        } else if (e.name == 't') {
          inText = !e.isSelfClosing && phonetic == 0;
        }
      } else if (e is XmlEnd) {
        if (e.name == 'si') strings.add(current.toString());
        if (e.name == 'rPh') phonetic--;
        if (e.name == 't') inText = false;
      } else if (inText && e is XmlText) {
        current.write(e.value);
      }
    }
  }
  return strings;
}

/// Zero-based column of a reference such as "AB12".
int? columnIndex(String reference) {
  var column = 0;
  for (var i = 0; i < reference.length; i++) {
    final c = reference.codeUnitAt(i);
    if (c < 65 || c > 90) break;
    column = column * 26 + c - 64;
  }
  return column == 0 || column > 16384 ? null : column - 1;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Turns an Excel day number into `yyyy-MM-dd[ HH:mm:ss]` or `HH:mm:ss`.
String? _serialToText(double serial, _Style style, bool date1904) {
  if (serial < 0 || serial > 2958465) return null;
  final seconds = (serial * 86400).round();
  final base = date1904 ? DateTime.utc(1904) : DateTime.utc(1899, 12, 30);
  final at = base.add(Duration(seconds: seconds));
  final clock = '${_two(at.hour)}:${_two(at.minute)}:${_two(at.second)}';
  if (style.time) return clock;
  final date = '${at.year}-${_two(at.month)}-${_two(at.day)}';
  return seconds % 86400 == 0 ? date : '$date $clock';
}

String _cellText(
  String type,
  String value,
  _Style style,
  List<String> strings,
  bool date1904,
) {
  switch (type) {
    case 's':
      final i = int.tryParse(value);
      return i != null && i >= 0 && i < strings.length ? strings[i] : '';
    case 'b':
      return value == '1' ? 'TRUE' : 'FALSE';
    case 'e':
      return ''; // #DIV/0! and friends
    case 'str' || 'inlineStr' || 'd':
      return value;
  }
  final number = double.tryParse(value);
  if (number == null || !number.isFinite) return value;
  if (style.date || style.time) {
    return _serialToText(number, style, date1904) ?? value;
  }
  if (number == number.roundToDouble() && number.abs() < 1e15) {
    final whole = number.toInt().toString();
    return style.pad > 0 && number >= 0 ? whole.padLeft(style.pad, '0') : whole;
  }
  return number.abs() < 1e15 ? number.toString() : value;
}

/// Streams the rows of one sheet as text, skipping empty rows. Formulas give
/// the value Excel last saved.
Stream<List<String>> readSheet(
  File file,
  String entry, {
  required bool date1904,
  required int maxColumns,
}) async* {
  final zip = await ZipReader.open(file);
  final styles = await _readStyles(zip);
  final strings = await _readSharedStrings(zip);

  var row = <String>[];
  var column = 0;
  var type = 'n';
  var style = const _Style();
  final value = StringBuffer();
  var inValue = false;
  await for (final batch in _tokens(zip, entry)) {
    for (final e in batch) {
      if (e is XmlStart) {
        switch (e.name) {
          case 'row':
            row = <String>[];
            column = 0;
          case 'c':
            final ref = e.attribute('r');
            column = (ref == null ? null : columnIndex(ref)) ?? column;
            type = e.attribute('t') ?? 'n';
            final s = int.tryParse(e.attribute('s') ?? '') ?? 0;
            style = s < styles.length ? styles[s] : const _Style();
            value.clear();
            if (e.isSelfClosing) column++;
          case 'v' || 't':
            inValue = !e.isSelfClosing;
        }
      } else if (e is XmlEnd) {
        switch (e.name) {
          case 'v' || 't':
            inValue = false;
          case 'c':
            final text = _cellText(
              type,
              value.toString(),
              style,
              strings,
              date1904,
            );
            if (text.isNotEmpty) {
              if (column >= maxColumns) {
                throw FormatException(
                  'The sheet has more than $maxColumns columns.',
                );
              }
              while (row.length < column) {
                row.add('');
              }
              row.length == column ? row.add(text) : row[column] = text;
            }
            column++;
          case 'row':
            if (row.isNotEmpty) yield row;
        }
      } else if (inValue && e is XmlText) {
        value.write(e.value);
      }
    }
  }
}
