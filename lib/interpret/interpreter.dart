import '../core/chart_spec.dart';
import '../data/profile/column_type.dart';
import '../data/query/query.dart';
import '../data/query/starter.dart';
import 'lexicon.dart';
import 'text.dart';

/// What the rules made of a question.
class Interpretation {
  const Interpretation({
    this.specs = const [],
    this.unknown = const [],
    this.problem,
  });

  /// One chart, or several if a word could mean different columns. Empty if
  /// the question was not understood at all.
  final List<ChartSpec> specs;

  /// Words that were not understood. A chart must not be shown as the answer
  /// while there are any.
  final List<String> unknown;

  /// Why the question could not be answered in full.
  final String? problem;

  bool get isSure => specs.length == 1 && unknown.isEmpty && problem == null;
}

/// A column name or cell value that a phrase refers to.
class _Name {
  _Name(this.column, [this.value]);
  final String column;
  final Object? value;
}

const _maxChoices = 3;

/// Turns a question in English, Hindi or a mix into a chart, using word lists
/// and the dataset's own column names and values. No model is involved.
class Interpreter {
  Interpreter(this.lexicon, this.columns, this.values) {
    for (final (name, _) in columns) {
      _columnNames
          .putIfAbsent(tokenise(name).join(' '), () => [])
          .add(_Name(name));
    }
    for (final e in values.entries) {
      for (final v in e.value) {
        final key = tokenise('$v').join(' ');
        // Single letters and bare numbers would match far too much.
        if (key.length < 2 || int.tryParse(key) != null) {
          continue;
        }
        _valueNames.putIfAbsent(key, () => []).add(_Name(e.key, v));
      }
    }
    // Single words that stand for a column: a shared idea ("bikri" for
    // sales_amt) or one word of a longer name.
    for (final (name, _) in columns) {
      final words = tokenise(name);
      final full = words.join(' ');
      // The last word says what a column holds (order_date is a date), unless
      // it is only a suffix (order_id is about orders).
      final head = words.length > 1 && _suffixes.contains(words.last)
          ? words[words.length - 2]
          : words.lastOrNull;
      for (final concept in lexicon.concepts) {
        if (concept.contains(full) || concept.contains(head)) {
          for (final phrase in concept) {
            _add(_aliases, phrase, name);
          }
        }
      }
    }
    final ideas = _aliases.keys.toSet();
    for (final (name, _) in columns) {
      final words = tokenise(name);
      if (words.length < 2) continue;
      for (final w in words) {
        if (w.length > 2 &&
            !ideas.contains(w) &&
            !lexicon.phrases.containsKey(w)) {
          _add(_aliases, w, name);
        }
      }
    }
  }

  static const _suffixes = {'id', 'no', 'name', 'amt', 'amount', 'code'};

  /// "cities" and "products" also find "city" and "product".
  static T? _lookUp<T>(Map<String, T> map, String phrase) =>
      map[phrase] ??
      (phrase.endsWith('ies')
          ? map['${phrase.substring(0, phrase.length - 3)}y']
          : null) ??
      (phrase.endsWith('s')
          ? map[phrase.substring(0, phrase.length - 1)]
          : null);

  final Lexicon lexicon;
  final List<Field> columns;

  /// Distinct values of the text columns.
  final Map<String, List<Object>> values;

  final _columnNames = <String, List<_Name>>{};
  final _valueNames = <String, List<_Name>>{};
  final _aliases = <String, List<_Name>>{};

  static void _add(Map<String, List<_Name>> map, String key, String column) {
    final list = map.putIfAbsent(key, () => []);
    if (!list.any((n) => n.column == column)) list.add(_Name(column));
  }

  ColumnType _typeOf(String column) =>
      columns.firstWhere((c) => c.$1 == column).$2;

  Interpretation interpret(String question) {
    final words = tokenise(question);
    if (words.isEmpty) return const Interpretation();

    Agg? agg;
    ChartKind? kind;
    Period? period;
    TimeGrain? grain;
    bool? ascending; // set by "top" and "lowest"
    int? limit;
    final named = <List<_Name>>[]; // each entry: what one phrase may mean
    final filters = <List<_Name>>[];
    final unknown = <String>[];
    final conflicts = <String>[];
    var understood = 0;

    T only<T>(T? before, T now, String what) {
      if (before != null && before != now) conflicts.add(what);
      return now;
    }

    var i = 0;
    while (i < words.length) {
      var matched = 0;
      // Longest phrase first. At equal length the dataset's own names win,
      // then the word lists, then looser column aliases.
      for (var n = words.length - i < 6 ? words.length - i : 6; n > 0; n--) {
        final phrase = words.sublist(i, i + n).join(' ');
        final column = _lookUp(_columnNames, phrase);
        final value = _valueNames[phrase];
        final meaning = lexicon.phrases[phrase];
        final alias = _lookUp(_aliases, phrase);
        if (column != null) {
          named.add(column);
        } else if (value != null) {
          filters.add(value);
        } else if (meaning != null) {
          switch (meaning) {
            case Ignore():
              break;
            case AggWord():
              agg = only(agg, meaning.agg, 'two kinds of summary');
            case RankWord():
              ascending = only(
                ascending,
                meaning.ascending,
                'both top and lowest',
              );
              final next = i + n < words.length
                  ? int.tryParse(words[i + n])
                  : null;
              final before = i > 0 ? int.tryParse(words[i - 1]) : null;
              if (next != null) {
                limit = next;
                matched = n + 1;
              } else if (before != null &&
                  unknown.isNotEmpty &&
                  unknown.last == words[i - 1]) {
                limit = before; // "5 सबसे ज़्यादा"
                unknown.removeLast();
              }
            case KindWord():
              kind = only(kind, meaning.kind, 'two chart types');
            case PeriodWord():
              period = only(period, meaning.period, 'two time periods');
            case GrainWord():
              grain = only(grain, meaning.grain, 'two date groupings');
          }
        } else if (alias != null) {
          named.add(alias);
        } else {
          continue;
        }
        if (meaning is! Ignore || column != null || value != null) understood++;
        if (matched == 0) matched = n;
        break;
      }
      if (matched == 0) {
        // Allow one slip in a long word.
        final near = {..._columnNames, ..._aliases}.entries
            .where((e) => nearlyEqual(words[i], e.key))
            .map((e) => e.value)
            .firstOrNull;
        if (near != null) {
          named.add(near);
          understood++;
        } else {
          unknown.add(words[i]);
        }
        matched = 1;
      }
      i += matched;
    }
    if (understood == 0) return Interpretation(unknown: unknown);

    // A value found in several columns cannot be placed.
    final equals = <String, Object>{};
    for (final options in filters) {
      final wanted = named.expand((n) => n).map((n) => n.column).toSet();
      final narrowed = options.where((o) => wanted.contains(o.column)).toList();
      final pick = narrowed.length == 1 ? narrowed.single : options.first;
      if (options.length > 1 && narrowed.length != 1) {
        conflicts.add('"${pick.value}" appears in more than one column');
      }
      if (equals.containsKey(pick.column) &&
          equals[pick.column] != pick.value) {
        conflicts.add('two values of ${pick.column}');
      }
      equals[pick.column] = pick.value!;
    }

    // Sort the named columns into values to total and columns to group by.
    final measures = <String>[];
    var measureChoices = const <String>[];
    final groups = <String>[];
    for (final options in named) {
      final numbers = [
        for (final o in options)
          if (roleFor(o.column, _typeOf(o.column)) == ColumnRole.measure)
            o.column,
      ];
      if (numbers.isNotEmpty) {
        if (numbers.any(measures.contains)) continue;
        if (numbers.length > 1) measureChoices = numbers;
        measures.add(numbers.first);
      } else if (agg == Agg.count &&
          _typeOf(options.first.column) == ColumnType.integer) {
        continue; // "how many orders" counts rows; it does not group by ID
      } else {
        final column = options.first.column;
        // "East region" filters by region; it does not also group by it.
        if (!groups.contains(column) && !equals.containsKey(column)) {
          groups.add(column);
        }
      }
    }
    if (measures.length > 1) conflicts.add('two values at once');

    final date = columns.where((c) => c.$2 == ColumnType.date).firstOrNull?.$1;
    final dates = [
      for (final g in groups)
        if (_typeOf(g) == ColumnType.date) g,
    ];
    final others = [
      for (final g in groups)
        if (_typeOf(g) != ColumnType.date) g,
    ];
    String? group = others.firstOrNull;
    // Naming the date column only matters when grouping by it.
    final overTime = grain != null || kind == ChartKind.line;
    if (group == null && (overTime || dates.isNotEmpty)) {
      group = dates.firstOrNull ?? date;
      if (group == null) conflicts.add('there is no date column');
    }
    if (others.length > 1 || (others.isNotEmpty && overTime)) {
      conflicts.add('grouping by two things');
    }
    if (period != null && date == null) {
      conflicts.add('there is no date column');
    }

    // Counting is meant by "how many", or when no number is involved.
    final counting = agg == Agg.count;
    final main = measureColumns(columns).firstOrNull;
    final asksForNumber = agg != null || ascending != null || group != null;
    var column = measures.firstOrNull;
    if (column == null &&
        !counting &&
        (asksForNumber || equals.isNotEmpty || period != null)) {
      column = main;
    }
    if (column == null &&
        !counting &&
        !asksForNumber &&
        equals.isEmpty &&
        period == null) {
      return Interpretation(
        unknown: unknown,
        problem: 'Say what you want to see.',
      );
    }
    Measure measure(String? name) => counting || name == null
        ? const Measure(Agg.count)
        : Measure(agg ?? Agg.sum, name);

    final chart =
        kind ??
        (group == null
            ? ChartKind.scorecard
            : _typeOf(group) == ColumnType.date
            ? ChartKind.line
            : ChartKind.bar);
    if (chart != ChartKind.scorecard && group == null) {
      conflicts.add('nothing to group by');
    }
    ChartSpec spec(String? name) => ChartSpec(
      kind: group == null ? ChartKind.scorecard : chart,
      measures: [measure(name)],
      dimension: group == null
          ? null
          : Dimension(
              group,
              _typeOf(group) == ColumnType.date
                  ? grain ?? TimeGrain.month
                  : null,
            ),
      filters: [
        for (final e in equals.entries) EqualsFilter(e.key, e.value),
        if (period != null && date != null) PeriodFilter(date, period),
      ],
      limit: group == null ? null : limit,
      ascending: group != null && (ascending ?? false),
    );

    return Interpretation(
      specs: [
        if (measureChoices.isNotEmpty && !counting)
          for (final m in measureChoices.take(_maxChoices)) spec(m)
        else
          spec(column),
      ],
      unknown: unknown,
      problem: conflicts.isEmpty
          ? null
          : 'I can\'t do this yet: ${conflicts.toSet().join(', ')}.',
    );
  }
}
