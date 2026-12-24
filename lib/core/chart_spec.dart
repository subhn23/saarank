import 'package:equatable/equatable.dart';

/// The one description of a chart. Tap editing, typed questions and any later
/// model all produce it, and only the query builder turns it into SQL.
enum ChartKind { bar, line, pie, table, scorecard }

enum Agg { sum, avg, count, min, max }

enum TimeGrain { day, month, quarter, year }

enum Period { thisMonth, lastMonth, thisYear, lastYear }

class Measure extends Equatable {
  const Measure(this.agg, [this.column]);

  final Agg agg;

  /// Null only for a count of rows.
  final String? column;

  @override
  List<Object?> get props => [agg, column];

  Map<String, Object?> toJson() => {'agg': agg.name, 'column': column};
}

class Dimension extends Equatable {
  const Dimension(this.column, [this.grain]);

  final String column;

  /// How dates are grouped; null for other columns.
  final TimeGrain? grain;

  @override
  List<Object?> get props => [column, grain];

  Map<String, Object?> toJson() => {'column': column, 'grain': grain?.name};
}

sealed class Filter extends Equatable {
  const Filter(this.column);
  final String column;

  Map<String, Object?> toJson();

  static Filter fromJson(Map<String, Object?> json) => switch (json['op']) {
    'equals' => EqualsFilter(json['column'] as String, json['value']!),
    'in' => InFilter(
      json['column'] as String,
      (json['value'] as List).cast<String>(),
    ),
    'period' => PeriodFilter(
      json['column'] as String,
      Period.values.byName(json['value'] as String),
    ),
    final op => throw FormatException('Unknown filter "$op"'),
  };
}

class EqualsFilter extends Filter {
  const EqualsFilter(super.column, this.value);
  final Object value;

  @override
  List<Object?> get props => [column, value];

  @override
  Map<String, Object?> toJson() => {
    'column': column,
    'op': 'equals',
    'value': value,
  };
}

/// Any of several values, each as shown; a blank cell is ''.
class InFilter extends Filter {
  const InFilter(super.column, this.values);
  final List<String> values;

  @override
  List<Object?> get props => [column, values];

  @override
  Map<String, Object?> toJson() => {
    'column': column,
    'op': 'in',
    'value': values,
  };
}

class PeriodFilter extends Filter {
  const PeriodFilter(super.column, this.period);
  final Period period;

  @override
  List<Object?> get props => [column, period];

  @override
  Map<String, Object?> toJson() => {
    'column': column,
    'op': 'period',
    'value': period.name,
  };
}

class ChartSpec extends Equatable {
  const ChartSpec({
    required this.kind,
    required this.measures,
    this.dimension,
    this.filters = const [],
    this.limit,
    this.ascending = false,
    this.splitBy,
  });

  factory ChartSpec.fromJson(Map<String, Object?> json) {
    if (json['version'] != 1) {
      throw const FormatException('Unknown chart version');
    }
    final dimension = json['dimension'] as Map<String, Object?>?;
    return ChartSpec(
      kind: ChartKind.values.byName(json['chart'] as String),
      measures: [
        for (final m in (json['measures'] as List).cast<Map<String, Object?>>())
          Measure(
            Agg.values.byName(m['agg'] as String),
            m['column'] as String?,
          ),
      ],
      dimension: dimension == null
          ? null
          : Dimension(
              dimension['column'] as String,
              TimeGrain.values
                  .where((g) => g.name == dimension['grain'])
                  .firstOrNull,
            ),
      filters: [
        for (final f in (json['filters'] as List).cast<Map<String, Object?>>())
          Filter.fromJson(f),
      ],
      limit: json['limit'] as int?,
      ascending: json['ascending'] == true,
      splitBy: json['splitBy'] as String?,
    );
  }

  final ChartKind kind;
  final List<Measure> measures;
  final Dimension? dimension;
  final List<Filter> filters;

  /// Keep only this many groups ("top 5"); null keeps the usual number.
  final int? limit;

  /// Smallest first, for "lowest" questions.
  final bool ascending;

  /// Divides each bar by the values of a second column.
  final String? splitBy;

  Map<String, Object?> toJson() => {
    'version': 1,
    'chart': kind.name,
    'measures': [for (final m in measures) m.toJson()],
    'dimension': dimension?.toJson(),
    'filters': [for (final f in filters) f.toJson()],
    'limit': ?limit,
    if (ascending) 'ascending': true,
    'splitBy': ?splitBy,
  };

  @override
  List<Object?> get props => [
    kind,
    measures,
    dimension,
    filters,
    limit,
    ascending,
    splitBy,
  ];
}
