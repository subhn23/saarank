import 'package:sqlite3/sqlite3.dart';

import '../../core/chart_spec.dart';
import '../profile/column_type.dart';
import '../db.dart';

typedef Field = (String, ColumnType);

/// Most groups returned for each chart kind.
const groupLimits = {
  ChartKind.bar: 20,
  ChartKind.line: 366,
  ChartKind.pie: 5,
  ChartKind.table: 200,
  ChartKind.scorecard: 1,
};

/// Parts of a split bar that get a colour of their own.
const maxSeries = 5;

class ChartRow {
  const ChartRow(this.label, this.values, [this.parts = const []]);
  final String label;
  final List<num?> values;

  /// The value divided among [ChartData.series].
  final List<num> parts;
}

class ChartData {
  const ChartData(
    this.rows, {
    this.groups = 0,
    this.other,
    this.series = const [],
    this.otherSeries = false,
    this.ignored = 0,
  });

  /// Names of the parts of a split bar.
  final List<String> series;

  /// The last of [series] gathers the less common values.
  final bool otherSeries;

  /// Rows left out because they have no number in the measured column.
  final int ignored;

  final List<ChartRow> rows;

  /// How many groups there are in all, shown or not.
  final int groups;

  /// Total of the groups left out, for sums and counts.
  final num? other;
}

/// Why [spec] cannot be drawn, or null if it can.
String? validateSpec(ChartSpec spec, List<Field> columns) {
  final types = {for (final (name, type) in columns) name: type};
  final used = [
    for (final m in spec.measures) ?m.column,
    ?spec.dimension?.column,
    ?spec.splitBy,
    for (final f in spec.filters) f.column,
  ];
  for (final name in used) {
    if (!types.containsKey(name)) return 'There is no column "$name".';
  }
  if (spec.measures.isEmpty) return 'Choose a value to show.';
  if (spec.kind != ChartKind.table && spec.measures.length != 1) {
    return 'This chart shows one value at a time.';
  }
  for (final m in spec.measures) {
    if (m.agg == Agg.count) continue;
    final type = types[m.column];
    if (type != ColumnType.integer && type != ColumnType.decimal) {
      return 'Sum, average, minimum and maximum need a number column.';
    }
  }
  final d = spec.dimension;
  if (spec.kind == ChartKind.scorecard) {
    if (d != null) return 'A scorecard shows one total.';
  } else if (d == null) {
    return 'Choose a column to group by.';
  }
  if (d != null && d.grain != null && types[d.column] != ColumnType.date) {
    return 'Only dates can be grouped by period.';
  }
  if (spec.splitBy != null) {
    final agg = spec.measures.first.agg;
    if (spec.kind != ChartKind.bar || (agg != Agg.sum && agg != Agg.count)) {
      return 'Only totals and counts can be split, in a bar chart.';
    }
    if (spec.splitBy == d?.column) return 'Split by a different column.';
  }
  for (final f in spec.filters) {
    if (f is PeriodFilter && types[f.column] != ColumnType.date) {
      return 'A time period needs a date column.';
    }
  }
  return null;
}

/// First and last day of [period], as stored (`yyyy-MM-dd`).
(String, String) periodRange(Period period, DateTime today) {
  final y = today.year, m = today.month;
  final (from, to) = switch (period) {
    Period.thisMonth => (DateTime.utc(y, m), DateTime.utc(y, m + 1)),
    Period.lastMonth => (DateTime.utc(y, m - 1), DateTime.utc(y, m)),
    Period.thisYear => (DateTime.utc(y), DateTime.utc(y + 1)),
    Period.lastYear => (DateTime.utc(y - 1), DateTime.utc(y)),
  };
  String day(DateTime d) => d.toIso8601String().substring(0, 10);
  return (day(from), day(to)); // [from, to)
}

/// Columns are stored as c0, c1, ... so names from a file never reach the SQL,
/// and every value is passed as a parameter.
ChartData runChart(
  Database db,
  ChartSpec spec,
  List<Field> columns,
  DateTime today, {
  String table = 'data',
}) {
  final problem = validateSpec(spec, columns);
  if (problem != null) throw FormatException(problem);
  String sql(String name) => 'c${columns.indexWhere((c) => c.$1 == name)}';

  final where = <String>[];
  final args = <Object?>[];
  for (final filter in spec.filters) {
    final c = sql(filter.column);
    switch (filter) {
      case EqualsFilter():
        where.add('$c = ?');
        args.add(filter.value);
      case InFilter():
        final marks = List.filled(filter.values.length, '?').join(', ');
        where.add("ifnull(CAST($c AS TEXT), '') IN ($marks)");
        args.addAll(filter.values);
      case PeriodFilter():
        final (from, to) = periodRange(filter.period, today);
        where.add('$c >= ? AND $c < ?');
        args.addAll([from, to]);
    }
  }
  final condition = where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}';

  final values = [
    for (final m in spec.measures)
      m.column == null
          ? 'COUNT(*)'
          : '${m.agg.name.toUpperCase()}(${sql(m.column!)})',
  ];
  // Blank cells count as rows but hold no number to total or average.
  final measured = spec.measures.first;
  final ignored = measured.column == null || measured.agg == Agg.count
      ? 0
      : db
                .select(
                  'SELECT COUNT(*) FROM $table'
                  '${condition.isEmpty ? ' WHERE' : '$condition AND'} '
                  '${sql(measured.column!)} IS NULL',
                  args,
                )
                .first
                .columnAt(0)
            as int;
  final d = spec.dimension;
  if (d == null) {
    final row = db.select(
      'SELECT ${values.join(', ')} FROM $table$condition',
      args,
    );
    return ChartData(
      [
        ChartRow('', [for (final v in row.first.values) v as num?]),
      ],
      groups: 1,
      ignored: ignored,
    );
  }

  final c = sql(d.column);
  final group = switch (d.grain) {
    null => c,
    TimeGrain.day => 'substr($c, 1, 10)',
    TimeGrain.month => 'substr($c, 1, 7)',
    TimeGrain.year => 'substr($c, 1, 4)',
    TimeGrain.quarter =>
      "substr($c, 1, 4) || '-Q' || ((CAST(substr($c, 6, 2) AS INTEGER) + 2) / 3)",
  };
  final grouped =
      'SELECT $group AS g, ${[for (var i = 0; i < values.length; i++) '${values[i]} AS v$i'].join(', ')} '
      'FROM $table$condition GROUP BY g';
  final summary = db
      .select('SELECT COUNT(*), TOTAL(v0) FROM ($grouped)', args)
      .first;
  final groups = summary.columnAt(0) as int;

  // A line runs through time (or its own order); the others rank by value.
  // When a line is too long, keep its latest points.
  final line = spec.kind == ChartKind.line;
  final order = line ? 'g DESC' : 'v0 ${spec.ascending ? 'ASC' : 'DESC'}, g';
  final most = groupLimits[spec.kind]!;
  final asked = spec.limit;
  final limit = asked == null || asked < 1 || asked > most ? most : asked;
  var rows = [
    for (final r in db.select('$grouped ORDER BY $order LIMIT $limit', args))
      ChartRow('${r.columnAt(0) ?? '(blank)'}', [
        for (var i = 1; i <= values.length; i++) r.columnAt(i) as num?,
      ]),
  ];
  if (line) rows = rows.reversed.toList();

  final adds =
      spec.measures.first.agg == Agg.sum ||
      spec.measures.first.agg == Agg.count;
  num? other;
  // "Top 5" asks for those alone; no "Other" total.
  if (adds && !line && asked == null && groups > rows.length) {
    final shown = rows.fold<num>(0, (a, r) => a + (r.values.first ?? 0));
    other = (summary.columnAt(1) as num) - shown;
  }
  final split = spec.splitBy;
  if (split == null) {
    return ChartData(rows, groups: groups, other: other, ignored: ignored);
  }

  // The series are chosen from all the data, so that a filter never changes
  // which colour a value has.
  final s = "ifnull(CAST(${sql(split)} AS TEXT), '')";
  final common = [
    for (final r in db.select(
      'SELECT $s AS s FROM $table GROUP BY s ORDER BY COUNT(*) DESC, s '
      'LIMIT ${maxSeries + 1}',
    ))
      r.columnAt(0) as String,
  ];
  final folded = common.length > maxSeries;
  final series = common.take(maxSeries).toList()..sort();
  final width = series.length + (folded ? 1 : 0);
  final parts = <String, List<num>>{};
  for (final r in db.select(
    'SELECT $group AS g, $s AS s, ${values.first} FROM $table$condition '
    'GROUP BY g, s',
    args,
  )) {
    final at = series.indexOf(r.columnAt(1) as String);
    final list = parts.putIfAbsent(
      '${r.columnAt(0) ?? '(blank)'}',
      () => List<num>.filled(width, 0),
    );
    list[at < 0 ? width - 1 : at] += (r.columnAt(2) as num?) ?? 0;
  }
  return ChartData(
    [
      for (final row in rows)
        ChartRow(row.label, row.values, parts[row.label] ?? const []),
    ],
    groups: groups,
    other: other,
    ignored: ignored,
    series: [
      for (final v in series) v.isEmpty ? '(blank)' : v,
      if (folded) 'Other',
    ],
    otherSeries: folded,
  );
}

ChartData runChartFile(
  String path,
  ChartSpec spec,
  List<Field> columns,
  DateTime today, {
  String table = 'data',
}) {
  final db = openDatabase(path, mode: OpenMode.readOnly);
  try {
    return runChart(db, spec, columns, today, table: table);
  } finally {
    db.close();
  }
}

/// The values of every label column, for matching words in a question.
Map<String, List<Object>> textValues(
  String path,
  List<Field> columns, {
  String table = 'data',
}) => {
  for (var i = 0; i < columns.length; i++)
    if (columns[i].$2.isLabel)
      columns[i].$1: distinctValues(path, i, limit: 1000, table: table),
};

/// Values offered when filtering on a column.
List<Object> distinctValues(
  String path,
  int column, {
  int limit = 100,
  String table = 'data',
}) {
  final db = openDatabase(path, mode: OpenMode.readOnly);
  try {
    return [
      for (final r in db.select(
        'SELECT DISTINCT c$column FROM $table WHERE c$column IS NOT NULL '
        'ORDER BY 1 LIMIT ?',
        [limit],
      ))
        r.columnAt(0) as Object,
    ];
  } finally {
    db.close();
  }
}
