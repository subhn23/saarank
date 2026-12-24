import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/query/search.dart';

void main() {
  late Directory dir;
  late Dataset vehicles;

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync();
    final store = DatasetStore(dir);
    final file = File('test/fixtures/book.xls');
    await importTables(file, await analyzeSheets(file), store.newPath(), 'x');
    vehicles = store.list().single.sheets.first;
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  RowPage find(RowQuery q) => searchFile(
    vehicles.path,
    vehicles.columns,
    q,
    table: vehicles.table,
    link: vehicles.linkTo(q.linked),
  );

  test('the other sheet\'s columns follow, matched on the key', () {
    expect(vehicles.linkable.map((s) => s.sheet), ['Owners']);
    expect(vehicles.linkTo('Owners')!.columns.map((c) => c.$1), [
      'Owners · owner',
    ]);
    final page = find(const RowQuery(linked: 'Owners'));
    expect([for (final r in page.rows) r.last], ['Asha', null]);
    expect(page.ids, [1, 2]);
  });

  test('linked columns can be searched and filtered', () {
    expect(find(const RowQuery(linked: 'Owners', text: 'asha')).ids, [1]);
    expect(
      find(
        const RowQuery(
          linked: 'Owners',
          filters: {
            'Owners · owner': [''],
          },
        ),
      ).ids,
      [2],
    );
    // Without the link there is no such column to find it in.
    expect(find(const RowQuery(text: 'asha')).matched, 0);
  });
}
