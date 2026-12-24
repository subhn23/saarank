import 'dart:io';

import 'package:excel_plus/excel_plus.dart';

/// Old binary .xls files are read whole; the format holds at most 65,536 rows
/// a sheet, so that is affordable.
Future<Excel> _open(File file) async {
  try {
    return Excel.decodeBytes(await file.readAsBytes());
  } catch (_) {
    throw const FormatException(
      'This file could not be read. If it is password-protected, save a copy '
      'without a password and try again.',
    );
  }
}

Future<List<String>> xlsSheets(File file) async {
  final names = [...(await _open(file)).tables.keys];
  if (names.isEmpty) {
    throw const FormatException('The workbook has no sheets with data.');
  }
  return names;
}

String _two(int n) => n.toString().padLeft(2, '0');

String _text(CellValue? value) => switch (value) {
  null => '',
  TextCellValue v => v.value.toString(),
  IntCellValue v => '${v.value}',
  DoubleCellValue v =>
    v.value == v.value.roundToDouble() && v.value.abs() < 1e15
        ? '${v.value.toInt()}'
        : '${v.value}',
  BoolCellValue v => v.value ? 'TRUE' : 'FALSE',
  DateCellValue v => '${v.year}-${_two(v.month)}-${_two(v.day)}',
  DateTimeCellValue v =>
    '${v.year}-${_two(v.month)}-${_two(v.day)} '
        '${_two(v.hour)}:${_two(v.minute)}:${_two(v.second)}',
  TimeCellValue v => '${_two(v.hour)}:${_two(v.minute)}:${_two(v.second)}',
  FormulaCellValue v => v.cachedValue?.toString() ?? '',
  CellErrorValue _ => '',
};

/// Rows of one sheet as text, skipping empty rows.
Stream<List<String>> readXlsSheet(
  File file,
  String sheet, {
  required int maxColumns,
}) async* {
  final table = (await _open(file)).tables[sheet]!;
  for (final cells in table.rows) {
    final row = [for (final c in cells) _text(c?.value)];
    while (row.isNotEmpty && row.last.isEmpty) {
      row.removeLast();
    }
    if (row.length > maxColumns) {
      throw FormatException('The sheet has more than $maxColumns columns.');
    }
    if (row.isNotEmpty) yield row;
  }
}
