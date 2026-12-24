import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/core/chart_spec.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/query/query.dart';
import 'package:saarank/state/chart_cubit.dart';
import 'package:saarank/ui/chart/format.dart';

// Totals by hand: East 100 + 300 = 400, West 200, North 50, blank region 10.
const csv = '''
date,region,sales,qty
05/11/2026,East,100,1
20/11/2026,West,200,2
01/12/2026,East,300,3
15/12/2026,North,50,
03/01/2025,,10,4
''';

void main() {
  late Directory dir;
  late Dataset data;
  final today = DateTime(2026, 12, 24);

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync();
    final file = File('${dir.path}/in.csv')..writeAsStringSync(csv);
    final store = DatasetStore(dir);
    await importTable(file, await analyzeFile(file), store.newPath(), 'x');
    data = store.list().single;
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  ChartData run(ChartSpec spec) =>
      runChartFile(data.path, spec, data.columns, today);

  List<(String, num?)> pairs(ChartData d) => [
    for (final r in d.rows) (r.label, r.values.first),
  ];

  ChartSpec spec(
    ChartKind kind, {
    Agg agg = Agg.sum,
    String? value = 'sales',
    Dimension? by = const Dimension('region'),
    List<Filter> filters = const [],
  }) => ChartSpec(
    kind: kind,
    measures: [Measure(agg, value)],
    dimension: by,
    filters: filters,
  );

  test('bar ranks groups by value', () {
    expect(pairs(run(spec(ChartKind.bar))), [
      ('East', 400),
      ('West', 200),
      ('North', 50),
      ('(blank)', 10),
    ]);
  });

  test('summaries ignore blanks', () {
    num? total(Agg agg, String? column) =>
        run(spec(ChartKind.scorecard, agg: agg, value: column, by: null))
            .rows
            .single
            .values
            .single;
    expect(total(Agg.sum, 'sales'), 660);
    expect(total(Agg.avg, 'qty'), 2.5);
    expect(total(Agg.min, 'sales'), 10);
    expect(total(Agg.max, 'sales'), 300);
    expect(total(Agg.count, null), 5);
    expect(total(Agg.count, 'qty'), 4);
  });

  test('line groups dates and keeps time order', () {
    final line = spec(
      ChartKind.line,
      by: const Dimension('date', TimeGrain.month),
    );
    expect(pairs(run(line)), [
      ('2025-01', 10),
      ('2026-11', 300),
      ('2026-12', 350),
    ]);
    final quarters = spec(
      ChartKind.line,
      by: const Dimension('date', TimeGrain.quarter),
    );
    expect(pairs(run(quarters)), [('2025-Q1', 10), ('2026-Q4', 650)]);
  });

  test('filters by period and value', () {
    final last = spec(
      ChartKind.bar,
      filters: const [PeriodFilter('date', Period.lastMonth)],
    );
    expect(pairs(run(last)), [('West', 200), ('East', 100)]);
    final east = spec(
      ChartKind.bar,
      filters: const [
        EqualsFilter('region', 'East'),
        PeriodFilter('date', Period.thisYear),
      ],
    );
    expect(pairs(run(east)), [('East', 400)]);
    expect(periodRange(Period.lastMonth, DateTime(2026, 1, 3)), (
      '2025-12-01',
      '2026-01-01',
    ));
  });

  test('values are parameters, never SQL', () {
    final attack = spec(
      ChartKind.bar,
      filters: const [EqualsFilter('region', "' OR 1=1 --")],
    );
    expect(run(attack).rows, isEmpty);
    expect(
      () => run(spec(ChartKind.bar, value: 'sales) FROM data --')),
      throwsFormatException,
    );
  });

  test('rejects charts that make no sense', () {
    String? problem(ChartSpec s) => validateSpec(s, data.columns);
    expect(problem(spec(ChartKind.bar, value: 'region')), isNotNull);
    expect(problem(spec(ChartKind.bar, by: null)), isNotNull);
    expect(problem(spec(ChartKind.scorecard)), isNotNull);
    expect(
      problem(
        spec(ChartKind.bar, by: const Dimension('region', TimeGrain.month)),
      ),
      isNotNull,
    );
  });

  test('a spec survives JSON', () {
    final original = spec(
      ChartKind.line,
      by: const Dimension('date', TimeGrain.month),
      filters: const [
        EqualsFilter('region', 'East'),
        PeriodFilter('date', Period.thisYear),
      ],
    );
    final json = jsonDecode(jsonEncode(original.toJson()));
    expect(ChartSpec.fromJson(json as Map<String, Object?>), original);
  });

  test('the first chart is total sales by region', () {
    expect(defaultSpec(data.columns), spec(ChartKind.bar));
  });

  test('numbers use Indian grouping', () {
    expect(formatNumber(1234567), '12,34,567');
    expect(formatNumber(-1234.5), '-1,234.5');
    expect(formatNumber(999), '999');
    expect(formatNumber(2.0), '2');
    expect(formatCompact(250000), '2.5L');
    expect(formatCompact(30000000), '3Cr');
  });

  test(
    'cubit: changes re-run the chart, and a slow old result is dropped',
    () async {
      Future<ChartData> slowFirst(
        String path,
        ChartSpec s,
        List<Field> c,
      ) async {
        if (s.kind == ChartKind.bar) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        return runChartFile(path, s, c, today);
      }

      final cubit = ChartCubit(data, run: slowFirst);
      await cubit.setKind(ChartKind.pie);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(cubit.state.spec.kind, ChartKind.pie);
      expect(cubit.state.data!.rows.first.label, 'East');

      await cubit.setKind(ChartKind.line);
      expect(
        cubit.state.spec.dimension,
        const Dimension('date', TimeGrain.month),
      );
      await cubit.setKind(ChartKind.scorecard);
      expect(cubit.state.data!.rows.single.values.single, 660);
      await cubit.setFilterColumn('region');
      await cubit.setFilterValue('West');
      expect(cubit.state.data!.rows.single.values.single, 200);
      await cubit.close();
    },
  );
}
