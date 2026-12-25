import '../core/chart_spec.dart';
import '../data/query/query.dart';
import '../core/format.dart';

/// Names a sentence can list before it says too much to be useful.
const _mostNames = 3;

/// A few plain sentences about a chart, in English or Hindi. Every figure comes
/// from [data]; a fact that the rows returned cannot prove is left out.
List<String> summarise(ChartSpec spec, ChartData data, {bool hindi = false}) {
  // A scorecard is already one number, and a table of several values has no
  // one value to speak about.
  if (spec.kind == ChartKind.scorecard || spec.measures.length != 1) {
    return const [];
  }
  final rows = [
    for (final r in data.rows)
      if (r.values.first != null) (r.label, r.values.first!),
  ];
  if (rows.length < 2) return const [];

  final line = spec.kind == ChartKind.line;
  final all = data.groups <= data.rows.length;
  final agg = spec.measures.first.agg;
  final adds = agg == Agg.sum || agg == Agg.count;

  num? total;
  if (adds && (all || data.other != null)) {
    total = rows.fold<num>(data.other ?? 0, (a, r) => a + r.$2);
  }
  // Shares of a total mean nothing when some parts are negative.
  final shares =
      total != null &&
      total > 0 &&
      (data.other ?? 0) >= 0 &&
      rows.every((r) => r.$2 >= 0);

  final values = [for (final r in rows) r.$2]..sort();
  final low = values.first, high = values.last;
  List<String> at(num v) => [
    for (final r in rows)
      if (r.$2 == v) r.$1,
  ];

  final out = <String>[];
  if (total != null) {
    final n = formatNumber(total);
    out.add(hindi ? 'कुल: $n।' : 'Total: $n.');
  }

  if (line && spec.dimension?.grain != null) {
    out.add(_trend(rows.first, rows.last, hindi));
  }

  // A ranked chart that was cut short holds only one end of the ranking.
  final knowsHigh = all || (!line && !spec.ascending);
  final knowsLow = all || (!line && spec.ascending);
  if (low != high) {
    final top = at(high), bottom = at(low);
    if (knowsHigh && top.length <= _mostNames) {
      var share = '';
      if (shares && top.length == 1) {
        final p = _percent(high / total);
        share = hindi ? ' (कुल का $p)' : ' ($p of the total)';
      }
      final names = top.join(', '), n = formatNumber(high);
      out.add(
        hindi
            ? 'सबसे ज़्यादा: $names, $n$share।'
            : 'Highest: $names, $n$share.',
      );
    }
    if (knowsLow && bottom.length <= _mostNames) {
      final names = bottom.join(', '), n = formatNumber(low);
      out.add(hindi ? 'सबसे कम: $names, $n।' : 'Lowest: $names, $n.');
    }
  }

  if (all && rows.length >= 6) out.addAll(_outliers(rows, values, hindi));
  return out;
}

String _percent(num fraction) =>
    '${formatNumber((fraction * 1000).round() / 10)}%';

/// The first point against the last. It says nothing about the path between.
String _trend((String, num) first, (String, num) last, bool hindi) {
  final (from, a) = first;
  final (to, b) = last;
  final x = formatNumber(a), y = formatNumber(b);
  if (a == b) {
    return hindi
        ? '$from और $to में बराबर: $x।'
        : 'The same in $from and $to: $x.';
  }
  final sign = b > a ? '+' : '−';
  final change = a > 0 && b >= 0
      ? ' ($sign${_percent((b - a).abs() / a)})'
      : '';
  if (hindi) {
    final verb = b > a ? 'बढ़कर' : 'घटकर';
    return '$from में $x से $verb $to में $y$change।';
  }
  final verb = b > a ? 'Up' : 'Down';
  return '$verb from $x in $from to $y in $to$change.';
}

/// Values far outside the middle half: the usual 1.5 × IQR rule.
List<String> _outliers(List<(String, num)> rows, List<num> sorted, bool hindi) {
  double quartile(double q) {
    final at = (sorted.length - 1) * q;
    final below = sorted[at.floor()], above = sorted[at.ceil()];
    return below + (above - below) * (at - at.floor());
  }

  final q1 = quartile(0.25), q3 = quartile(0.75);
  final reach = (q3 - q1) * 1.5;
  if (reach <= 0) return const [];
  String? say(bool Function(num) unusual, String en, String hi) {
    final names = [
      for (final r in rows)
        if (unusual(r.$2)) r.$1,
    ];
    if (names.isEmpty || names.length > _mostNames) return null;
    return hindi ? '$hi: ${names.join(', ')}।' : '$en: ${names.join(', ')}.';
  }

  return [
    ?say((v) => v > q3 + reach, 'Unusually high', 'असामान्य रूप से ज़्यादा'),
    ?say((v) => v < q1 - reach, 'Unusually low', 'असामान्य रूप से कम'),
  ];
}
