import 'package:equatable/equatable.dart';
import 'package:sqlite3/sqlite3.dart';

import '../profile/column_type.dart';
import 'query.dart';
import '../db.dart';

/// What the user is looking for in the rows. Columns are referred to by name,
/// so that a saved search still works after a file update.
class RowQuery extends Equatable {
  const RowQuery({
    this.text = '',
    this.columns = const [],
    this.filters = const {},
    this.linked,
  });

  factory RowQuery.fromJson(Map<String, Object?> json) => RowQuery(
    text: json['text'] as String? ?? '',
    linked: json['linked'] as String?,
    columns: (json['columns'] as List? ?? const []).cast<String>(),
    filters: {
      for (final e
          in (json['filters'] as Map<String, Object?>? ?? const {}).entries)
        e.key: (e.value as List).cast<String>(),
    },
  );

  final String text;

  /// Another sheet whose columns are shown beside this one's.
  final String? linked;

  /// Columns the text is looked for in; empty means all.
  final List<String> columns;

  /// Column to accepted values, as shown. A blank cell is ''.
  final Map<String, List<String>> filters;

  bool get isEmpty => text.trim().isEmpty && filters.isEmpty;

  RowQuery copyWith({
    String? text,
    List<String>? columns,
    Map<String, List<String>>? filters,
  }) => RowQuery(
    text: text ?? this.text,
    columns: columns ?? this.columns,
    filters: filters ?? this.filters,
    linked: linked,
  );

  Map<String, Object?> toJson() => {
    'text': text,
    'columns': columns,
    'filters': filters,
    'linked': ?linked,
  };

  @override
  List<Object?> get props => [text, columns, filters, linked];
}

/// A second sheet matched to the first by their key columns.
class Link {
  const Link({
    required this.table,
    required this.key,
    required this.otherKey,
    required this.columns,
    required this.stored,
    required this.spaceless,
  });

  final String table;

  /// Positions of the two key columns.
  final int key, otherKey;

  /// The other sheet's columns, without its key (which repeats this one's),
  /// named after the sheet, and where each is stored.
  final List<Field> columns;
  final List<int> stored;

  /// Keys are codes, so spacing does not count.
  final bool spaceless;
}

class RowPage {
  const RowPage(this.rows, this.matched, [this.ids = const []]);

  final List<List<Object?>> rows;

  /// The stored row number of each of [rows].
  final List<int> ids;

  /// How many rows match in all.
  final int matched;
}

final _spaces = RegExp(r'\s+');
final _oddSpacing = RegExp(r'\s\s|[\t\n\r]');
final _digit = RegExp(r'\d');
final _letter = RegExp('[A-Z]');

/// Text looked for in cells, prepared once for the whole table.
class Needle {
  Needle(String typed)
    : text = typed.trim().toUpperCase().replaceAll(_spaces, ' ') {
    joined = text.replaceAll(' ', '');
    // A stored number cannot contain letters ('E' and 'INFINITY' aside).
    _wordy = _letter.hasMatch(text.replaceAll('E', ''));
  }

  final String text;
  late final String joined;
  late final bool _wordy;

  /// Whether [cell] contains the text, ignoring case. A code such as a vehicle
  /// number is found however it is spaced.
  bool matches(Object? cell) {
    if (cell == null || (cell is num && _wordy)) return false;
    var value = '$cell'.toUpperCase();
    if (value.contains(_oddSpacing)) {
      value = value.trim().replaceAll(_spaces, ' ');
    }
    if (value.contains(text)) return true;
    if (value.length > 30 || (text == joined && !value.contains(' '))) {
      return false;
    }
    return value.replaceAll(' ', '').contains(joined) &&
        value.contains(_digit) &&
        value.contains(_letter);
  }
}

/// One page of the rows that match [query].
RowPage searchRows(
  Database db,
  List<Field> columns,
  RowQuery query, {
  int offset = 0,
  int limit = 50,
  String table = 'data',
  Link? link,
}) {
  var id = 'rowid';
  if (link != null) {
    (table, columns) = _join(db, table, columns, link);
    id = 'rid';
  }
  final indexOf = {for (var i = 0; i < columns.length; i++) columns[i].$1: i};
  final where = <String>[];
  final args = <Object?>[];

  final needle = Needle(query.text);
  if (needle.text.isNotEmpty) {
    // One call for a whole row costs much less than one for every cell.
    db.createFunction(
      functionName: 'found',
      deterministic: true,
      function: (cells) => cells.any(needle.matches) ? 1 : 0,
    );
    final chosen = [for (final name in query.columns) ?indexOf[name]];
    final searched = chosen.isEmpty ? [...indexOf.values] : chosen;
    // SQLite limits how many values a function may be given.
    where.add(
      '(${[for (var i = 0; i < searched.length; i += 100) 'found(${searched.skip(i).take(100).map((c) => 'c$c').join(', ')})'].join(' OR ')})',
    );
  }
  for (final MapEntry(:key, :value) in query.filters.entries) {
    final i = indexOf[key];
    if (i == null || value.isEmpty) continue;
    final marks = List.filled(value.length, '?').join(', ');
    where.add("ifnull(CAST(c$i AS TEXT), '') IN ($marks)");
    args.addAll(value);
  }

  RowPage page(String ending, List<Object?> args, int matched) {
    final found = db.select(
      link == null
          ? 'SELECT rowid, * FROM $table $ending'
          : 'SELECT * FROM $table $ending',
      args,
    );
    return RowPage(
      [for (final r in found) r.values.sublist(1)],
      matched,
      [for (final r in found) r.columnAt(0) as int],
    );
  }

  if (where.isEmpty) {
    final all =
        db.select('SELECT count(*) FROM $table').first.columnAt(0) as int;
    return page('LIMIT $limit OFFSET $offset', const [], all);
  }
  // Read the table once: the matching ids give both the count and the page.
  final ids = [
    for (final r in db.select(
      'SELECT $id FROM $table WHERE ${where.join(' AND ')}',
      args,
    ))
      r.columnAt(0) as int,
  ];
  final shown = ids.skip(offset).take(limit).join(', ');
  return page('WHERE $id IN ($shown)', const [], ids.length);
}

/// Puts the linked sheet's columns after this sheet's, in a temporary view
/// whose columns are again c0, c1, ... preceded by the row number `rid`.
(String, List<Field>) _join(
  Database db,
  String table,
  List<Field> columns,
  Link link,
) {
  db.createFunction(
    functionName: 'keyed',
    argumentCount: const AllowedArgumentCount(1),
    deterministic: true,
    function: (a) =>
        normaliseKey(a[0], link.spaceless ? ColumnType.code : ColumnType.text),
  );
  // Temporary tables can be made even when the file is opened read-only.
  db.execute('CREATE TEMP TABLE link (k TEXT PRIMARY KEY, id INTEGER)');
  db.execute(
    'INSERT OR IGNORE INTO link SELECT keyed(c${link.otherKey}), rowid '
    "FROM ${link.table} WHERE keyed(c${link.otherKey}) <> ''",
  );
  final names = [
    for (var i = 0; i < columns.length; i++) 'a.c$i AS c$i',
    for (final (n, i) in link.stored.indexed) 'b.c$i AS c${columns.length + n}',
  ];
  db.execute(
    'CREATE TEMP VIEW joined AS SELECT a.rowid AS rid, ${names.join(', ')} '
    'FROM $table a LEFT JOIN link ON link.k = keyed(a.c${link.key}) '
    'LEFT JOIN ${link.table} b ON b.rowid = link.id ORDER BY a.rowid',
  );
  return ('joined', [...columns, ...link.columns]);
}

/// Values of one column to choose from, narrowed by [find]. A blank cell is ''.
List<String> filterChoices(
  Database db,
  int column, {
  String find = '',
  int limit = 200,
  String table = 'data',
}) {
  final pattern = find.trim().replaceAllMapped(
    RegExp(r'[\\%_]'),
    (m) => '\\${m[0]}',
  );
  return [
    for (final r in db.select(
      "SELECT DISTINCT ifnull(CAST(c$column AS TEXT), '') AS v FROM $table "
      "WHERE v LIKE ? ESCAPE '\\' ORDER BY c$column LIMIT ?",
      ['%$pattern%', limit],
    ))
      r.columnAt(0) as String,
  ];
}

RowPage searchFile(
  String path,
  List<Field> columns,
  RowQuery query, {
  int offset = 0,
  String table = 'data',
  Link? link,
}) {
  final db = openDatabase(path, mode: OpenMode.readOnly);
  try {
    return searchRows(
      db,
      columns,
      query,
      offset: offset,
      table: table,
      link: link,
    );
  } finally {
    db.close();
  }
}

List<String> filterChoicesFile(
  String path,
  int column,
  String find, {
  String table = 'data',
}) {
  final db = openDatabase(path, mode: OpenMode.readOnly);
  try {
    return filterChoices(db, column, find: find, table: table);
  } finally {
    db.close();
  }
}
