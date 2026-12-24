import 'package:sqlite3/sqlite3.dart';

import '../../core/chart_spec.dart';
import '../profile/column_type.dart';
import 'query.dart';
import '../db.dart';

final _money = RegExp(
  'amount|amt|sales|revenue|total|value',
  caseSensitive: false,
);

/// The number columns worth totalling, money-like ones first.
List<String> measureColumns(List<Field> columns) {
  final numbers = [
    for (final (name, type) in columns)
      if (roleFor(name, type) == ColumnRole.measure) name,
  ];
  return [
    ...numbers.where(_money.hasMatch),
    ...numbers.where((n) => !_money.hasMatch(n)),
  ];
}

/// Text columns that make useful groups, with how many values each has. Skips
/// columns with one value, a different value on nearly every row, or the same
/// grouping as an earlier column (such as a translated copy).
List<(String, int)> _categories(
  Database db,
  List<Field> columns,
  String table,
) {
  final rows =
      db.select('SELECT COUNT(*) FROM $table').first.columnAt(0) as int;
  int count(String what) =>
      db
              .select(
                'SELECT COUNT(*) FROM (SELECT DISTINCT $what FROM $table)',
              )
              .first
              .columnAt(0)
          as int;
  final found = <(int, int)>[]; // column index, distinct values
  for (var i = 0; i < columns.length; i++) {
    if (!columns[i].$2.isLabel) continue;
    final n = count('c$i');
    if (n < 2 || (n > 20 && n > rows / 2)) continue;
    final copy = found.any((f) => f.$2 == n && count('c${f.$1}, c$i') == n);
    if (!copy) found.add((i, n));
  }
  return [for (final (i, n) in found) (columns[i].$1, n)];
}

/// A first dashboard chosen from the shape of the data.
List<ChartSpec> starterDashboard(
  Database db,
  List<Field> columns, {
  String table = 'data',
}) {
  final measures = measureColumns(columns);
  final main = measures.isEmpty
      ? const Measure(Agg.count)
      : Measure(Agg.sum, measures.first);
  final date = columns.where((c) => c.$2 == ColumnType.date).firstOrNull?.$1;
  final categories = _categories(db, columns, table);
  // Few values suit a pie; a moderate number suits ranked bars.
  final ranked = [...categories]..sort((a, b) => a.$2.compareTo(b.$2));
  final small = ranked.where((c) => c.$2 <= 8).toList();
  final pie = small.length > 1 ? small[1].$1 : null;
  final bars = [
    for (final (name, _) in categories)
      if (name != pie) name,
  ].take(2);

  ChartSpec total(Measure m) =>
      ChartSpec(kind: ChartKind.scorecard, measures: [m]);
  return [
    total(main),
    if (measures.isNotEmpty) total(const Measure(Agg.count)),
    if (date != null)
      ChartSpec(
        kind: ChartKind.line,
        measures: [main],
        dimension: Dimension(date, TimeGrain.month),
      ),
    for (final name in bars)
      ChartSpec(
        kind: ChartKind.bar,
        measures: [main],
        dimension: Dimension(name),
      ),
    if (pie != null)
      ChartSpec(
        kind: ChartKind.pie,
        measures: [main],
        dimension: Dimension(pie),
      ),
  ];
}

List<ChartSpec> starterDashboardFile(
  String path,
  List<Field> columns, {
  String table = 'data',
}) {
  final db = openDatabase(path, mode: OpenMode.readOnly);
  try {
    return starterDashboard(db, columns, table: table);
  } finally {
    db.close();
  }
}
