import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/import/background.dart';
import 'package:saarank/data/import/csv_reader.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/profile/column_type.dart';
import 'package:saarank/data/query/search.dart';

List<List<Object?>> rowsOf(Dataset d) =>
    searchFile(d.path, d.columns, const RowQuery()).rows;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync());
  tearDown(() => dir.deleteSync(recursive: true));

  File write(List<int> bytes) =>
      File('${dir.path}/in.csv')..writeAsBytesSync(bytes);

  test('parser handles quotes and line endings split across chunks', () {
    const text = 'a,b\r\n"x,1","say ""hi""\nthere"\r\n\r\n2,';
    for (var size = 1; size <= text.length; size++) {
      final parser = CsvParser(',');
      final rows = [
        for (var i = 0; i < text.length; i += size)
          ...parser.add(text.substring(i, (i + size).clamp(0, text.length))),
        ...parser.close(),
      ];
      expect(rows, [
        ['a', 'b'],
        ['x,1', 'say "hi"\nthere'],
        ['2', ''],
      ], reason: 'chunk size $size');
    }
  });

  test('an unclosed quote is an error', () {
    final parser = CsvParser(',')..add('a\n"oops');
    expect(parser.close, throwsFormatException);
  });

  test('separator comes from the header line', () {
    expect(detectDelimiter('a;b;c\n1,5;2;3'), ';');
    expect(detectDelimiter('a\tb\n'), '\t');
    expect(detectDelimiter('only\n'), ',');
  });

  test('numbers: grouping, codes and Devanagari digits', () {
    expect(parseInteger('1,23,456'), 123456);
    expect(parseInteger('1,234,567'), 1234567);
    expect(parseInteger('१२३'), 123);
    expect(parseDecimal('₹-1.5'), isNull);
    expect(parseDecimal('-₹1,000.50'), -1000.5);
    expect(parseInteger('007'), isNull);
    expect(parseInteger('1,2'), isNull);
    expect(parseInteger('9876543210123456'), isNull);
  });

  test('dates are day-first unless the data says otherwise', () {
    ColumnProfiler of(List<String> v) => ColumnProfiler()..addAll(v);
    expect(parseDate('05/03/2026', of(['05/03/2026']).dateOrder), '2026-03-05');
    final us = of(['05/03/2026', '12/31/2026']);
    expect(us.type, ColumnType.date);
    expect(us.dateOrder, DateOrder.monthFirst);
    expect(parseDate('5-Jan-26', DateOrder.dayFirst), '2026-01-05');
    expect(
      parseDate('2026-01-05T09:30:00Z', DateOrder.dayFirst),
      '2026-01-05 09:30:00',
    );
    expect(parseDate('31/02/2026', DateOrder.dayFirst), isNull);
  });

  test('ID-like numbers are categories', () {
    expect(roleFor('order_id', ColumnType.integer), ColumnRole.dimension);
    expect(roleFor('Year', ColumnType.integer), ColumnRole.dimension);
    expect(roleFor('amount', ColumnType.decimal), ColumnRole.measure);
    expect(roleFor('paid', ColumnType.decimal), ColumnRole.measure);
  });

  test('imports a file with Hindi headers and messy values', () async {
    final file = write([
      0xEF, 0xBB, 0xBF, // BOM
      ...utf8.encode(
        'तारीख,क्षेत्र,sales,sales,pin\n'
        '01/04/2026,पूर्व,"1,23,456",2.5,007001\n'
        '02/04/2026,"West, outer",NA,3,751001\n'
        '03/04/2026,North\n',
      ),
    ]);
    final analysis = await analyzeFile(file);
    expect(analysis.columns.map((c) => c.name), [
      'तारीख', 'क्षेत्र', 'sales', 'sales (2)', 'pin', //
    ]);
    expect(analysis.columns.map((c) => c.type), [
      ColumnType.date,
      ColumnType.text,
      ColumnType.integer,
      ColumnType.decimal,
      ColumnType.text,
    ]);
    final store = DatasetStore(dir);
    await importTable(file, analysis, store.newPath(), 'sales.csv');
    final data = store.list().single;
    expect(data.rows, 3);
    expect(rowsOf(data), [
      ['2026-04-01', 'पूर्व', 123456, 2.5, '007001'],
      ['2026-04-02', 'West, outer', null, 3.0, '751001'],
      ['2026-04-03', 'North', null, null, null],
    ]);
  });

  test('reads UTF-16 and Latin-1 files', () async {
    final utf16 = [
      0xFF,
      0xFE,
      for (final c in 'नाम\tn\nअ\t1\n'.codeUnits) ...[c & 255, c >> 8],
    ];
    var a = await analyzeFile(write(utf16));
    expect(a.columns.first.name, 'नाम');
    expect((a.source as CsvSource).delimiter, '\t');
    a = await analyzeFile(write(latin1.encode('café,n\nx,1\n')));
    expect(a.columns.first.name, 'café');
  });

  test('rejects damaged, old Excel and header-only files', () {
    expect(analyzeFile(write([0xD0, 0xCF, 0x11, 0xE0])), throwsFormatException);
    expect(analyzeFile(write([0x50, 0x4B, 3, 4])), throwsFormatException);
    expect(analyzeFile(write(utf8.encode('a,b\n'))), throwsFormatException);
  });

  test('background import works, and cancel leaves nothing behind', () async {
    final text = StringBuffer('a,b\n');
    for (var i = 0; i < 200000; i++) {
      text.writeln('$i,x');
    }
    final file = write(utf8.encode('$text'));
    final analysis = await (await analyzeInBackground(
      file.path,
      (_) {},
    )).result;
    final store = DatasetStore(Directory('${dir.path}/store')..createSync());

    late final void Function() cancel;
    final stopped = await importInBackground(
      file.path,
      analysis!,
      store.newPath(),
      'x',
      (_) => cancel(), //
    );
    cancel = stopped.cancel;
    expect(await stopped.result, isNull);
    expect(store.directory.listSync(), isEmpty);

    final full = await importInBackground(
      file.path,
      analysis,
      store.newPath(),
      'x',
      (_) {}, //
    );
    expect(await full.result, isTrue);
    expect(store.list().single.rows, 200000);
  });
}

extension on ColumnProfiler {
  void addAll(List<String> values) => values.forEach(add);
}
