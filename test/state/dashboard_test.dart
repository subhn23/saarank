import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/core/chart_spec.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/query/query.dart';
import 'package:saarank/data/query/starter.dart';
import 'package:saarank/state/dashboard_cubit.dart';

void main() {
  late Directory dir;
  late DatasetStore store;
  late Dataset data;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync();
    final text = StringBuffer(
      'id,date,region,क्षेत्र,status,city,note,country,sales,qty\n',
    );
    const regions = [('East', 'पूर्व'), ('West', 'पश्चिम'), ('North', 'उत्तर')];
    const statuses = ['Paid', 'Due', 'Returned', 'Held'];
    for (var i = 0; i < 60; i++) {
      final (en, hi) = regions[i % 3];
      text.writeln(
        '$i,0${1 + i % 9}/10/2026,$en,$hi,${statuses[i % 4]},City ${i % 12},'
        'note $i,India,${100 + i},${1 + i % 5}',
      );
    }
    final file = File('${dir.path}/in.csv')..writeAsStringSync('$text');
    store = DatasetStore(Directory('${dir.path}/store')..createSync());
    await importTable(file, await analyzeFile(file), store.newPath(), 'x');
    data = store.list().single;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  DashboardCubit open() => DashboardCubit(
    store: store,
    dataset: data,
    run: (d, spec) async =>
        runChartFile(d.path, spec, d.columns, DateTime(2026, 12, 24)),
    build: (d) async => starterDashboardFile(d.path, d.columns),
  );

  test('starter picks useful charts and skips useless columns', () {
    final specs = starterDashboardFile(data.path, data.columns);
    expect(
      [for (final s in specs) (s.kind, s.dimension?.column)],
      [
        (ChartKind.scorecard, null),
        (ChartKind.scorecard, null),
        (ChartKind.line, 'date'),
        // Not क्षेत्र (same grouping as region), note (all different) or
        // country (one value).
        (ChartKind.bar, 'region'),
        (ChartKind.bar, 'city'),
        (ChartKind.pie, 'status'),
      ],
    );
    expect(specs.first.measures.single, const Measure(Agg.sum, 'sales'));
  });

  test('the dashboard is filled, changed and saved', () async {
    var cubit = open();
    await cubit.ready;
    expect(cubit.state.tiles, hasLength(6));
    expect(cubit.state.tiles!.every((t) => t.data != null), isTrue);
    expect(cubit.state.tiles!.first.data!.rows.single.values.single, 7770);

    const average = ChartSpec(
      kind: ChartKind.scorecard,
      measures: [Measure(Agg.avg, 'qty')],
    );
    await cubit.update(0, average);
    await cubit.remove(1);
    await cubit.add(average);
    await cubit.close();

    cubit = open();
    await cubit.ready;
    final specs = [for (final t in cubit.state.tiles!) t.spec];
    expect(specs, hasLength(6));
    expect(specs.first, average);
    expect(specs.last, average);
    await cubit.close();
  });

  test('an emptied dashboard stays empty', () async {
    store.writeDashboards(data, const [Dashboard('Overview', [])]);
    final cubit = open();
    await cubit.ready;
    expect(cubit.state.tiles, isEmpty);
    await cubit.close();
  });
}
