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
    final file = File('${dir.path}/in.csv')
      ..writeAsStringSync(
        'region,status,sales\n'
        'East,Paid,100\nEast,Due,50\nEast,Paid,\nWest,Due,200\nWest,,10\n',
      );
    store = DatasetStore(Directory('${dir.path}/store')..createSync());
    await importTable(file, await analyzeFile(file), store.newPath(), 'x');
    data = store.list().single;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  ChartData run(ChartSpec spec) =>
      runChartFile(data.path, spec, data.columns, DateTime(2026, 12, 25));

  const byRegion = ChartSpec(
    kind: ChartKind.bar,
    measures: [Measure(Agg.sum, 'sales')],
    dimension: Dimension('region'),
    splitBy: 'status',
  );

  test('a split bar divides each total, and counts what it left out', () {
    final chart = run(byRegion);
    expect(chart.series, ['(blank)', 'Due', 'Paid']);
    expect(
      [
        for (final r in chart.rows) [r.label, r.values.first, r.parts],
      ],
      [
        [
          'West',
          210,
          [10, 200, 0],
        ],
        [
          'East',
          150,
          [0, 50, 100],
        ],
      ],
    );
    expect(chart.ignored, 1);
    expect(ChartSpec.fromJson(byRegion.toJson()), byRegion);
  });

  test('several values of a column can be kept, blank among them', () {
    const spec = ChartSpec(
      kind: ChartKind.scorecard,
      measures: [Measure(Agg.sum, 'sales')],
      filters: [
        InFilter('status', ['Due', '']),
      ],
    );
    expect(run(spec).rows.single.values.single, 260);
    expect(ChartSpec.fromJson(spec.toJson()), spec);
  });

  test('dashboards are added, reordered, deleted and remembered', () async {
    DashboardCubit open() => DashboardCubit(
      store: store,
      dataset: data,
      run: (d, spec) async => run(spec),
      build: (d) async => starterDashboardFile(d.path, d.columns),
    );
    var cubit = open();
    await cubit.ready;
    await cubit.create('Mine', const [byRegion]);
    await cubit.create('Mine');
    expect(cubit.state.names, ['Overview', 'Mine', 'Mine (2)']);
    await cubit.deleteCurrent();
    final first = cubit.state.tiles!.single.spec;
    const total = ChartSpec(
      kind: ChartKind.scorecard,
      measures: [Measure(Agg.count)],
    );
    await cubit.add(total);
    await cubit.move(1, -1);
    expect([for (final t in cubit.state.tiles!) t.spec], [total, first]);
    expect(cubit.state.tiles!.every((t) => t.data != null), isTrue);
    await cubit.close();

    cubit = open();
    await cubit.ready;
    expect(cubit.state.names, ['Overview', 'Mine']);
    await cubit.select(1);
    expect(cubit.state.tiles!.first.spec, total);
    await cubit.close();
  });

  test(
    'switching while charts are being calculated leaves none empty',
    () async {
      final cubit = DashboardCubit(
        store: store,
        dataset: data,
        run: (d, spec) async {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          return run(spec);
        },
        build: (d) async => starterDashboardFile(d.path, d.columns),
      );
      await cubit.ready;
      final made = cubit.create('Two', const [byRegion, byRegion]);
      final back = cubit.select(0);
      await Future.wait([made, back]);
      expect(cubit.state.current, 0);
      expect(cubit.state.tiles!.every((t) => t.data != null), isTrue);
      await cubit.close();
    },
  );
}
