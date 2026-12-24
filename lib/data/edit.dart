import 'package:sqlite3/sqlite3.dart';

import 'dataset_store.dart';
import 'profile/column_type.dart';
import 'db.dart';

/// One change to a stored row, newest first in [rowHistory].
class Change {
  const Change(
    this.column,
    this.before,
    this.after,
    this.at, {
    required this.byEdit,
  });

  /// Null when the row itself was added by a file update.
  final String? column;
  final String? before;
  final String? after;
  final DateTime at;

  /// Made in the app, not taken from a file.
  final bool byEdit;
}

void createHistory(Database db) => db.execute(
  'CREATE TABLE IF NOT EXISTS changes (sheet TEXT, row INTEGER, col TEXT, '
  'before TEXT, after TEXT, edit INTEGER, at INTEGER)',
);

void logChange(
  Database db,
  String table,
  int row,
  String? column,
  Object? before,
  Object? after, {
  required bool byEdit,
}) => db.execute('INSERT INTO changes VALUES (?, ?, ?, ?, ?, ?, ?)', [
  table,
  row,
  column,
  before?.toString(),
  after?.toString(),
  byEdit ? 1 : 0,
  DateTime.now().millisecondsSinceEpoch,
]);

/// The stored value for what was typed into a column.
/// Throws [FormatException] if it does not fit the column's type.
Object? parseInput(String text, ColumnType type) {
  if (text.trim().isEmpty) return null;
  // Typed dates are year-month-day, so the order cannot be mistaken.
  final value = switch (type) {
    ColumnType.text || ColumnType.code => text.trim(),
    _ => convertValue(text, type, DateOrder.dayFirst),
  };
  if (value != null) return value;
  throw FormatException(switch (type) {
    ColumnType.integer => 'Enter a whole number',
    ColumnType.decimal => 'Enter a number',
    ColumnType.date => 'Enter a date as YYYY-MM-DD',
    ColumnType.boolean => 'Enter yes or no',
    _ => 'Enter a value',
  });
}

/// Saves new values (by column name) for one row. The key column cannot be
/// changed, because file updates match rows by it.
void editRow(Dataset dataset, int row, Map<String, Object?> values) {
  if (values.containsKey(dataset.key)) {
    throw ArgumentError('The key column cannot be edited.');
  }
  final db = openDatabase(dataset.path);
  try {
    createHistory(db);
    db.execute('BEGIN');
    for (final MapEntry(key: name, :value) in values.entries) {
      final i = dataset.columns.indexWhere((c) => c.$1 == name);
      if (i < 0) continue;
      final found = db.select(
        'SELECT c$i FROM ${dataset.table} WHERE rowid = ?',
        [row],
      );
      if (found.isEmpty || found.first.columnAt(0) == value) continue;
      final before = found.first.columnAt(0) as Object?;
      db.execute('UPDATE ${dataset.table} SET c$i = ? WHERE rowid = ?', [
        value,
        row,
      ]);
      logChange(db, dataset.table, row, name, before, value, byEdit: true);
    }
    db.execute('COMMIT');
  } finally {
    db.close(); // Anything not committed is rolled back.
  }
}

List<Change> rowHistory(Dataset dataset, int row) {
  final db = openDatabase(dataset.path, mode: OpenMode.readOnly);
  try {
    final has = db.select("SELECT 1 FROM sqlite_master WHERE name = 'changes'");
    if (has.isEmpty) return const [];
    return [
      for (final r in db.select(
        'SELECT col, before, after, edit, at FROM changes '
        'WHERE sheet = ? AND row = ? ORDER BY rowid DESC',
        [dataset.table, row],
      ))
        Change(
          r['col'] as String?,
          r['before'] as String?,
          r['after'] as String?,
          DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
          byEdit: r['edit'] == 1,
        ),
    ];
  } finally {
    db.close();
  }
}
