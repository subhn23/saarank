import '../../core/chart_spec.dart';

const aggLabels = {
  Agg.sum: 'Total',
  Agg.avg: 'Average',
  Agg.count: 'Count',
  Agg.min: 'Lowest',
  Agg.max: 'Highest',
};

const _periodWords = {
  Period.thisMonth: 'this month',
  Period.lastMonth: 'last month',
  Period.thisYear: 'this year',
  Period.lastYear: 'last year',
};

String measureLabel(Measure m) =>
    m.column == null ? 'Count of rows' : '${aggLabels[m.agg]} of ${m.column}';

/// "Total of sales by region · East · last month"
String chartTitle(ChartSpec spec) {
  final d = spec.dimension;
  final by = d == null
      ? ''
      : d.grain == null
      ? ' by ${d.column}'
      : ' by ${d.grain!.name}';
  return [
    '${measureLabel(spec.measures.first)}$by'
        '${spec.splitBy == null ? '' : ' and ${spec.splitBy}'}',
    if (spec.limit != null)
      '${spec.ascending ? 'bottom' : 'top'} ${spec.limit}'
    else if (spec.ascending)
      'lowest first',
    for (final f in spec.filters)
      switch (f) {
        EqualsFilter() => '${f.value}',
        InFilter() =>
          f.values.length > 3
              ? '${f.values.length} values of ${f.column}'
              : f.values.map((v) => v.isEmpty ? '(blank)' : v).join(', '),
        PeriodFilter() => _periodWords[f.period]!,
      },
  ].join(' · ');
}
