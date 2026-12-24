import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/profile/column_type.dart';
import 'package:saarank/data/query/search.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync());
  tearDown(() => dir.deleteSync(recursive: true));

  List<List<Object?>> rowsOf(Dataset d) =>
      searchFile(d.path, d.columns, const RowQuery(), table: d.table).rows;

  test('every sheet of an old .xls file, skipping empty ones', () async {
    final file = File('test/fixtures/book.xls');
    final sheets = await analyzeSheets(file);
    expect([for (final s in sheets) s.sheetName], ['Vehicles', 'Owners']);
    expect(
      [for (final c in sheets.first.columns) c.type],
      [
        ColumnType.code,
        ColumnType.date,
        ColumnType.decimal,
        ColumnType.text,
        ColumnType.boolean,
      ],
    );
    expect(sheets.first.key, 0);

    final store = DatasetStore(dir);
    await importTables(file, sheets, store.newPath(), 'book.xls');
    final data = store.list().single;
    expect(data.sheets.map((s) => (s.sheet, s.table, s.rows, s.key)), [
      ('Vehicles', 'data', 2, 'vehicle'),
      ('Owners', 'data2', 1, 'vehicle'),
    ]);
    expect(rowsOf(data.sheets[0]).first, [
      'XX01AB0001',
      '2026-04-01',
      1200.5,
      'पूर्व',
      'TRUE',
    ]);
    expect(rowsOf(data.sheets[1]), [
      ['XX01AB0001', 'Asha'],
    ]);
  });

  test('dashboards and views are kept per sheet', () async {
    final file = File('test/fixtures/book.xls');
    final store = DatasetStore(dir);
    await importTables(file, await analyzeSheets(file), store.newPath(), 'x');
    final sheets = store.list().single.sheets;
    store.writeViews(sheets[1], {'a': const RowQuery(text: 'asha')});
    expect(store.readViews(sheets[1]).keys, ['a']);
    expect(store.readViews(sheets[0]), isEmpty);
  });

  test('a key that stops being unique is dropped', () async {
    // "1,000" and "1000" differ as text but are the same number.
    final file = File('${dir.path}/in.csv')
      ..writeAsStringSync('n,v\n"1,000",a\n1000,b\n');
    final a = await analyzeFile(file);
    expect(a.key, isNull);
    a.key = 0;
    final store = DatasetStore(dir);
    await importTable(file, a, store.newPath(), 'x');
    expect(store.list().single.key, isNull);
  });

  test('a dataset imported by an earlier version still opens', () {
    final path = '${dir.path}/1.db';
    final db = sqlite3.open(path);
    db.execute('CREATE TABLE data (c0 TEXT)');
    db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
    final meta = {
      'name': 'old',
      'rows': '0',
      'columns': jsonEncode([
        {'name': 'a', 'type': 'text'},
      ]),
    };
    for (final e in meta.entries) {
      db.execute('INSERT INTO meta VALUES (?, ?)', [e.key, e.value]);
    }
    db.close();
    final data = DatasetStore(dir).list().single;
    expect((data.name, data.table, data.sheets.length), ('old', 'data', 1));
  });
}
