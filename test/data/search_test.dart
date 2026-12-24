import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/query/search.dart';
import 'package:saarank/state/rows_cubit.dart';

void main() {
  late Directory dir;
  late DatasetStore store;

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync();
    final file = File('${dir.path}/in.csv')
      ..writeAsStringSync(
        [
          'vehicle,owner,city,fee',
          'XX01AB 0001,Asha Rao,Raipur,100',
          'XX02CD0002,Ravi  Kumar,Cuttack,250',
          'XX03EF 0003,अनिल,नागपुर,100',
          'XX04GH0004,100% Traders,,75',
          for (var i = 0; i < 60; i++) 'ZZ$i,filler,Puri,1',
        ].join('\n'),
      );
    store = DatasetStore(dir);
    await importTable(file, await analyzeFile(file), store.newPath(), 'x');
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  RowPage find(RowQuery query, [int offset = 0]) {
    final d = store.list().single;
    return searchFile(d.path, d.columns, query, offset: offset);
  }

  List<Object?> owners(RowQuery query) => [
    for (final r in find(query).rows) r[1],
  ];

  test('text is found in any column, ignoring case and spacing', () {
    expect(owners(const RowQuery(text: 'asha')), ['Asha Rao']);
    expect(owners(const RowQuery(text: 'ravi kumar')), ['Ravi  Kumar']);
    expect(owners(const RowQuery(text: 'xx01ab0001')), ['Asha Rao']);
    expect(owners(const RowQuery(text: 'XX02 CD 0002')), ['Ravi  Kumar']);
    expect(owners(const RowQuery(text: 'नागपुर')), ['अनिल']);
    // Spaces are only ignored in codes.
    expect(owners(const RowQuery(text: 'asharao')), isEmpty);
  });

  test('chosen columns and several filters narrow the result', () {
    expect(owners(const RowQuery(text: '100', columns: ['fee'])), [
      'Asha Rao',
      'अनिल',
    ]);
    expect(
      owners(
        const RowQuery(
          filters: {
            'fee': ['100', '75'],
            'city': ['Raipur', ''],
          },
        ),
      ),
      ['Asha Rao', '100% Traders'],
    );
  });

  test('pages of fifty with the number of matches', () {
    final first = find(const RowQuery());
    expect((first.rows.length, first.matched), (50, 64));
    expect(find(const RowQuery(), 50).rows.length, 14);
  });

  test('a saved view is kept and can be deleted', () async {
    final cubit = RowsCubit(
      store: store,
      dataset: store.list().single,
      search: (path, columns, query, offset) async =>
          searchFile(path, columns, query, offset: offset),
    );
    await cubit.ready;
    await cubit.filter('city', ['Puri']);
    expect(cubit.state.page!.matched, 60);
    cubit.saveView('Puri only');
    expect(store.readViews(cubit.dataset)['Puri only'], cubit.state.query);
    cubit.deleteView('Puri only');
    expect(store.readViews(cubit.dataset), isEmpty);
    await cubit.close();
  });
}
