import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/core/chart_spec.dart';
import 'package:saarank/data/query/query.dart';
import 'package:saarank/summary/summary.dart';

ChartSpec spec(
  ChartKind kind, {
  Agg agg = Agg.sum,
  TimeGrain? grain,
  bool ascending = false,
  int? limit,
}) => ChartSpec(
  kind: kind,
  measures: [Measure(agg, 'sales')],
  dimension: Dimension('d', grain),
  ascending: ascending,
  limit: limit,
);

ChartData data(Map<String, num?> values, {int? groups, num? other}) =>
    ChartData(
      [
        for (final e in values.entries) ChartRow(e.key, [e.value]),
      ],
      groups: groups ?? values.length,
      other: other,
    );

void main() {
  test('total, highest with its share, and lowest', () {
    expect(summarise(spec(ChartKind.bar), data({'East': 600, 'West': 400})), [
      'Total: 1,000.',
      'Highest: East, 600 (60% of the total).',
      'Lowest: West, 400.',
    ]);
  });

  test('the same facts in Hindi', () {
    expect(
      summarise(
        spec(ChartKind.bar),
        data({'East': 600, 'West': 400}),
        hindi: true,
      ),
      [
        'कुल: 1,000।',
        'सबसे ज़्यादा: East, 600 (कुल का 60%)।',
        'सबसे कम: West, 400।',
      ],
    );
  });

  test('groups left out count towards the total but are not the lowest', () {
    final s = summarise(
      spec(ChartKind.bar),
      data({'a': 50, 'b': 30}, groups: 9, other: 20),
    );
    expect(s, ['Total: 100.', 'Highest: a, 50 (50% of the total).']);
  });

  test('a top 2 gives no total, and a bottom 2 gives no highest', () {
    expect(
      summarise(
        spec(ChartKind.bar, limit: 2),
        data({'a': 5, 'b': 3}, groups: 9),
      ),
      ['Highest: a, 5.'],
    );
    expect(
      summarise(
        spec(ChartKind.bar, limit: 2, ascending: true),
        data({'z': 1, 'y': 2}, groups: 9),
      ),
      ['Lowest: z, 1.'],
    );
  });

  test('averages are not added up', () {
    expect(
      summarise(spec(ChartKind.bar, agg: Agg.avg), data({'a': 5, 'b': 3})),
      ['Highest: a, 5.', 'Lowest: b, 3.'],
    );
  });

  test('a line says how it moved from first to last', () {
    final line = spec(ChartKind.line, agg: Agg.avg, grain: TimeGrain.month);
    expect(
      summarise(line, data({'2026-01': 100, '2026-02': 125})).first,
      'Up from 100 in 2026-01 to 125 in 2026-02 (+25%).',
    );
    expect(
      summarise(line, data({'2026-01': 100, '2026-02': 50}), hindi: true).first,
      '2026-01 में 100 से घटकर 2026-02 में 50 (−50%)।',
    );
    expect(
      summarise(line, data({'2026-01': -10, '2026-02': 50})).first,
      'Up from -10 in 2026-01 to 50 in 2026-02.',
    );
  });

  test('a line cut short says nothing about highest or lowest', () {
    final s = summarise(
      spec(ChartKind.line, grain: TimeGrain.day),
      data({'a': 1, 'b': 2}, groups: 900),
    );
    expect(s, ['Up from 1 in a to 2 in b (+100%).']);
  });

  test('a value far from the rest is pointed out', () {
    final s = summarise(
      spec(ChartKind.bar, agg: Agg.avg),
      data({'a': 100, 'b': 12, 'c': 11, 'd': 10, 'e': 9, 'f': 8}),
    );
    expect(s, contains('Unusually high: a.'));
  });

  test('negative parts give no share', () {
    final s = summarise(spec(ChartKind.bar), data({'a': 10, 'b': -5}));
    expect(s[1], 'Highest: a, 10.');
  });

  test('nothing to compare gives nothing to say', () {
    expect(summarise(spec(ChartKind.bar), data({'a': 1})), isEmpty);
    expect(summarise(spec(ChartKind.bar), data({'a': 1, 'b': null})), isEmpty);
    expect(
      summarise(spec(ChartKind.bar, agg: Agg.avg), data({'a': 1, 'b': 1})),
      isEmpty,
    );
  });
}
