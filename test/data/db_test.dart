import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/core/chart_spec.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/db.dart';
import 'package:saarank/data/import/background.dart';
import 'package:saarank/data/query/query.dart';

void main() {
  late Directory dir;
  late DatasetStore store;
  late File csv;

  setUp(() {
    dir = Directory.systemTemp.createTempSync();
    csv = File('${dir.path}/in.csv')
      ..writeAsStringSync('region,sales\nZanzibar,100\nZanzibar,50\n');
    store = DatasetStore(Directory('${dir.path}/store')..createSync());
  });
  tearDown(() {
    databaseKey = null;
    dir.deleteSync(recursive: true);
  });

  Future<String> import() async {
    final path = store.newPath();
    final sheets = await (await analyzeInBackground(csv.path, (_) {})).result;
    final done = await importInBackground(csv.path, sheets!, path, 'x', (_) {});
    await done.result;
    return path;
  }

  bool readable(String path) =>
      String.fromCharCodes(File(path).readAsBytesSync()).contains('Zanzibar');

  Future<num?> total() {
    final data = store.list().single;
    final path = data.path;
    final columns = data.columns;
    const spec = ChartSpec(
      kind: ChartKind.scorecard,
      measures: [Measure(Agg.sum, 'sales')],
    );
    return runIsolated(() => runChartFile(path, spec, columns, DateTime(2026)))
        .then((d) => d.rows.single.values.single);
  }

  test(
    'an imported dataset is encrypted and opens only with its key',
    () async {
      databaseKey = newDatabaseKey();
      final path = await import();
      expect(isPlaintextDatabase(File(path)), isFalse);
      expect(readable(path), isFalse);
      expect(await total(), 150);

      databaseKey = newDatabaseKey();
      expect(store.list(), isEmpty);
      expect(File(path).existsSync(), isTrue);
    },
  );

  test('a dataset from before is encrypted and keeps its rows', () async {
    final path = await import();
    expect(readable(path), isTrue);

    databaseKey = newDatabaseKey();
    encryptPlainDatabases(store.directory);
    expect(isPlaintextDatabase(File(path)), isFalse);
    expect(readable(path), isFalse);
    expect(await total(), 150);
    expect(store.directory.listSync(), hasLength(1));
    // Running it again changes nothing.
    encryptPlainDatabases(store.directory);
    expect(await total(), 150);
  });
}
