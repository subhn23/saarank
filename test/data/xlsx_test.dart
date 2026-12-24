import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/import/xlsx_reader.dart';
import 'package:saarank/data/profile/column_type.dart';
import 'package:saarank/data/query/search.dart';

// Made with: python3 tool/make_xlsx.py fixture test/fixtures/book.xlsx
final book = File('test/fixtures/book.xlsx');

List<List<Object?>> rowsOf(Dataset d) =>
    searchFile(d.path, d.columns, const RowQuery()).rows;

void main() {
  test('cell references give column numbers', () {
    expect(columnIndex('A1'), 0);
    expect(columnIndex('AB12'), 27);
    expect(columnIndex('12'), isNull);
  });

  test(
    'reads a sheet with titles, dates, codes and unlabelled columns',
    () async {
      final a = await analyzeFile(book);
      expect(a.sheets, ['Data', 'दूसरी']);
      expect(a.skippedRows, 1);
      expect(a.rows, 3);
      expect(a.columns.map((c) => c.name), [
        'तारीख', 'क्षेत्र', 'amount', 'code', 'paid', 'at', 'Column 7', //
      ]);
      expect(a.columns[0].type, ColumnType.date);
      expect(a.columns[2].type, ColumnType.decimal);
      expect(a.columns[3].type, ColumnType.text);

      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = DatasetStore(dir);
      await importTable(book, a, store.newPath(), 'book.xlsx');
      expect(rowsOf(store.list().single), [
        ['2026-04-01', 'पूर्व', 123456.0, '007001', 'TRUE', '09:00:00', null],
        [
          '2026-04-02 12:00:00',
          'North & <West>',
          0.30000000000000004,
          '751001',
          'FALSE',
          null,
          null,
        ],
        [null, null, null, null, null, null, 'note'],
      ]);
    },
  );

  test('another sheet can be chosen', () async {
    final a = await analyzeFile(book, sheet: 1);
    expect(a.columns.map((c) => c.name), ['a', 'b']);
    expect(a.rows, 1);
  });
}
