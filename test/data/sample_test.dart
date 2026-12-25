import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/profile/column_type.dart';

void main() {
  test('the sample file is read with the types it should have', () async {
    final found = await analyzeFile(File('samples/shop_sales.csv'));
    final columns = found.columns;
    final types = {for (final c in columns) c.name: c.type};
    expect(types['date'], ColumnType.date);
    expect(types['amount'], ColumnType.integer);
    expect(types['paid'], ColumnType.boolean);
  });
}
