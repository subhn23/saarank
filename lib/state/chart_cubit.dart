import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/chart_spec.dart';
import '../data/dataset_store.dart';
import '../data/profile/column_type.dart';
import '../data/query/query.dart';
import '../data/query/starter.dart';
import '../data/db.dart';

class ChartState extends Equatable {
  const ChartState({
    required this.spec,
    this.data,
    this.error,
    this.filterValues = const [],
  });

  final ChartSpec spec;

  /// Null while loading.
  final ChartData? data;
  final String? error;

  /// Choices for the column being filtered on.
  final List<Object> filterValues;

  @override
  List<Object?> get props => [spec, data, error, filterValues];
}

typedef ChartRunner = Future<ChartData> Function(
  Dataset dataset,
  ChartSpec spec,
);

Future<ChartData> runInBackground(Dataset dataset, ChartSpec spec) {
  final today = DateTime.now();
  final path = dataset.path, columns = dataset.columns, table = dataset.table;
  return runIsolated(
    () => runChartFile(path, spec, columns, today, table: table),
  );
}

/// The chart a new one starts from.
ChartSpec defaultSpec(List<Field> columns) {
  final value = measureColumns(columns).firstOrNull;
  final measure = value == null
      ? const Measure(Agg.count)
      : Measure(Agg.sum, value);
  for (final (name, type) in columns) {
    if (type.isLabel) {
      return ChartSpec(
        kind: ChartKind.bar,
        measures: [measure],
        dimension: Dimension(name),
      );
    }
  }
  for (final (name, type) in columns) {
    if (type == ColumnType.date) {
      return ChartSpec(
        kind: ChartKind.line,
        measures: [measure],
        dimension: Dimension(name, TimeGrain.month),
      );
    }
  }
  return ChartSpec(kind: ChartKind.scorecard, measures: [measure]);
}

class ChartCubit extends Cubit<ChartState> {
  ChartCubit(this.dataset, {ChartSpec? initial, this._run = runInBackground})
    : super(ChartState(spec: initial ?? defaultSpec(dataset.columns))) {
    final filter = state.spec.filters
        .where((f) => f is! PeriodFilter)
        .firstOrNull;
    _filterColumn = filter?.column;
    _load(state.spec, filter == null ? const [] : _valuesOf(filter.column));
  }

  final Dataset dataset;
  final ChartRunner _run;
  var _latest = 0;

  List<Field> get columns => dataset.columns;

  ColumnType? _typeOf(String? name) =>
      columns.where((c) => c.$1 == name).firstOrNull?.$2;

  List<String> get numberColumns => [
    for (final (name, type) in columns)
      if (type == ColumnType.integer || type == ColumnType.decimal) name,
  ];

  Dimension _dimension(String column) => Dimension(
    column,
    _typeOf(column) == ColumnType.date ? TimeGrain.month : null,
  );

  Future<void> setKind(ChartKind kind) {
    final spec = state.spec;
    var dimension = spec.dimension;
    final date = dateColumn;
    if (kind == ChartKind.scorecard) {
      dimension = null;
    } else if (kind == ChartKind.line && date != null) {
      // A line implies an order, so it runs through time, not across names.
      if (_typeOf(dimension?.column) != ColumnType.date) {
        dimension = _dimension(date);
      }
    } else {
      dimension ??= _dimension(columns.first.$1);
    }
    return _change(kind: kind, dimension: () => dimension);
  }

  /// Null means "count rows".
  Future<void> setValue(String? column) {
    final agg = state.spec.measures.first.agg;
    final measure = column == null
        ? const Measure(Agg.count)
        : Measure(agg == Agg.count ? Agg.sum : agg, column);
    return _change(measures: [measure]);
  }

  Future<void> setAgg(Agg agg) =>
      _change(measures: [Measure(agg, state.spec.measures.first.column)]);

  Future<void> setGroup(String column) =>
      _change(dimension: () => _dimension(column));

  Future<void> setGrain(TimeGrain grain) =>
      _change(dimension: () => Dimension(state.spec.dimension!.column, grain));

  /// The date column the period filter applies to.
  String? get dateColumn =>
      columns.where((c) => c.$2 == ColumnType.date).firstOrNull?.$1;

  Future<void> setPeriod(Period? period) => _change(
    filters: [
      ...state.spec.filters.where((f) => f is! PeriodFilter),
      if (period != null) PeriodFilter(dateColumn!, period),
    ],
  );

  List<Object> _valuesOf(String column) => distinctValues(
    dataset.path,
    columns.indexWhere((c) => c.$1 == column),
    table: dataset.table,
  );

  /// Chooses the column to filter on; no value is applied yet.
  Future<void> setFilterColumn(String? column) {
    final values = column == null ? const <Object>[] : _valuesOf(column);
    _filterColumn = column;
    return _change(
      filters: [...state.spec.filters.whereType<PeriodFilter>()],
      filterValues: values,
    );
  }

  String? _filterColumn;
  String? get filterColumn => _filterColumn;

  /// The values now being filtered on.
  List<String> get filterChosen => [
    for (final f in state.spec.filters)
      if (f is InFilter) ...f.values else if (f is EqualsFilter) '${f.value}',
  ];

  Future<void> setFilterValues(List<String> values) => _change(
    filters: [
      ...state.spec.filters.whereType<PeriodFilter>(),
      if (values.isNotEmpty) InFilter(_filterColumn!, values),
    ],
  );

  Future<void> setSplit(String? column) => _change(splitBy: () => column);

  Future<void> _change({
    ChartKind? kind,
    List<Measure>? measures,
    Dimension? Function()? dimension,
    List<Filter>? filters,
    List<Object>? filterValues,
    String? Function()? splitBy,
  }) {
    final spec = ChartSpec(
      kind: kind ?? state.spec.kind,
      measures: measures ?? state.spec.measures,
      dimension: dimension == null ? state.spec.dimension : dimension(),
      filters: filters ?? state.spec.filters,
      limit: state.spec.limit,
      ascending: state.spec.ascending,
      splitBy: splitBy == null ? state.spec.splitBy : splitBy(),
    );
    // A split that no longer makes sense is dropped rather than refused.
    final agg = spec.measures.first.agg;
    final keep =
        spec.kind == ChartKind.bar &&
        (agg == Agg.sum || agg == Agg.count) &&
        spec.splitBy != spec.dimension?.column;
    return _load(
      keep || spec.splitBy == null
          ? spec
          : ChartSpec(
              kind: spec.kind,
              measures: spec.measures,
              dimension: spec.dimension,
              filters: spec.filters,
              limit: spec.limit,
              ascending: spec.ascending,
            ),
      filterValues ?? state.filterValues,
    );
  }

  Future<void> _load(ChartSpec spec, List<Object> filterValues) async {
    final request = ++_latest;
    emit(ChartState(spec: spec, filterValues: filterValues));
    ChartData? data;
    String? error = validateSpec(spec, columns);
    if (error == null) {
      try {
        data = await _run(dataset, spec);
      } on FormatException catch (e) {
        error = e.message;
      } catch (e) {
        error = 'The chart could not be calculated.';
      }
    }
    // A newer choice may have been made while this one was running.
    if (isClosed || request != _latest) return;
    emit(
      ChartState(
        spec: spec,
        data: data,
        error: error,
        filterValues: filterValues,
      ),
    );
  }
}
