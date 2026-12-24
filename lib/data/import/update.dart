import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../edit.dart';
import '../profile/column_type.dart';
import 'importer.dart';
import '../db.dart';

/// A cell edited in the app that the newer file would overwrite.
class Conflict {
  const Conflict({
    required this.id,
    required this.sheet,
    required this.key,
    required this.column,
    required this.mine,
    required this.theirs,
  });

  /// Identifies the cell when choosing to take the file's value.
  final String id;
  final String sheet;
  final String key;
  final String column;
  final Object? mine;
  final Object? theirs;
}

/// What re-importing a file did.
class UpdateSummary {
  var added = 0;
  var changed = 0;

  /// Stored rows the file no longer has. They are kept.
  var notInFile = 0;

  /// File rows with a blank or repeated key.
  var skippedRows = 0;

  /// Values that do not suit their column's type. The old ones are kept.
  var unfit = 0;

  /// Sheets without a key column, left as they were.
  final skippedSheets = <String>[];
  final conflicts = <Conflict>[];

  @override
  String toString() => [
    '$added rows added',
    '$changed cells changed',
    if (notInFile > 0) '$notInFile rows not in the file were kept',
    if (skippedRows > 0)
      '$skippedRows rows with a blank or repeated key skipped',
    if (unfit > 0) '$unfit values did not fit their column and were ignored',
    if (skippedSheets.isNotEmpty)
      'No key column, so not updated: ${skippedSheets.join(', ')}',
  ].join('\n');
}

/// Applies a newer copy of the file to the dataset at [dbPath], matching sheets
/// and columns by name and rows by key. A cell edited in the app is kept unless
/// its [Conflict.id] is in [useFile]. With [dryRun] nothing is saved.
Future<UpdateSummary> updateDataset(
  File file,
  String dbPath, {
  Set<String> useFile = const {},
  bool dryRun = false,
  Progress? onProgress,
}) async {
  final incoming = await analyzeSheets(file);
  final db = openDatabase(dbPath);
  try {
    createHistory(db);
    final meta = db.select("SELECT value FROM meta WHERE key = 'sheets'");
    final sheets = meta.isEmpty
        ? <Map<String, Object?>>[]
        : (jsonDecode(meta.first['value'] as String) as List)
              .cast<Map<String, Object?>>();
    if (sheets.every((s) => s['key'] == null)) {
      throw const FormatException(
        'This dataset has no key column, so rows cannot be matched. Import the '
        'file again and choose one.',
      );
    }
    final summary = UpdateSummary();
    db.execute('BEGIN');
    var tables = sheets.length;
    var done = 0;
    for (final analysis in incoming) {
      // A CSV has one unnamed sheet.
      final sheet = incoming.length == 1 && sheets.length == 1
          ? sheets.single
          : sheets
                .where(
                  (s) =>
                      (s['name'] as String).toLowerCase() ==
                      analysis.sheetName.toLowerCase(),
                )
                .firstOrNull;
      final rows = analysis.source.rows(file).skip(analysis.skippedRows + 1);
      if (sheet == null) {
        sheets.add(await _addSheet(db, ++tables, analysis, rows));
        summary.added += analysis.rows;
      } else {
        await _updateSheet(db, sheet, analysis, rows, useFile, summary);
      }
      onProgress?.call(done += analysis.rows);
    }
    db.execute("UPDATE meta SET value = ? WHERE key = 'sheets'", [
      jsonEncode(sheets),
    ]);
    db.execute(dryRun ? 'ROLLBACK' : 'COMMIT');
    return summary;
  } finally {
    db.close(); // Anything not committed is rolled back.
  }
}

Future<Map<String, Object?>> _addSheet(
  Database db,
  int number,
  Analysis analysis,
  Stream<List<String>> rows,
) async {
  final table = 'data$number';
  final columns = analysis.columns;
  db.execute(
    'CREATE TABLE $table (${[for (var i = 0; i < columns.length; i++) 'c$i'].join(', ')})',
  );
  final insert = db.prepare(
    'INSERT INTO $table VALUES (${List.filled(columns.length, '?').join(', ')})',
  );
  var count = 0;
  await for (final row in rows) {
    insert.execute([
      for (var i = 0; i < columns.length; i++)
        i < row.length
            ? convertValue(row[i], columns[i].type, columns[i].dateOrder)
            : null,
    ]);
    count++;
  }
  insert.close();
  final key = analysis.key;
  return {
    'name': analysis.sheetName,
    'table': table,
    'rows': count,
    'columns': [
      for (final c in columns) {'name': c.name, 'type': c.type.name},
    ],
    'key': ?(key == null ? null : columns[key].name),
  };
}

Future<void> _updateSheet(
  Database db,
  Map<String, Object?> sheet,
  Analysis analysis,
  Stream<List<String>> rows,
  Set<String> useFile,
  UpdateSummary summary,
) async {
  final table = sheet['table'] as String;
  final stored = (sheet['columns'] as List).cast<Map<String, Object?>>();
  String lower(Object? name) => (name as String).toLowerCase();
  final keyName = sheet['key'] as String?;
  final keyInFile = keyName == null
      ? -1
      : analysis.columns.indexWhere((c) => lower(c.name) == lower(keyName));
  if (keyInFile < 0) {
    summary.skippedSheets.add(
      (sheet['name'] as String).isEmpty ? 'this sheet' : '${sheet['name']}',
    );
    return;
  }

  // Match file columns to stored ones, adding any that are new.
  final target = <int>[];
  for (final column in analysis.columns) {
    var i = stored.indexWhere((c) => lower(c['name']) == lower(column.name));
    if (i < 0) {
      i = stored.length;
      db.execute('ALTER TABLE $table ADD COLUMN c$i');
      stored.add({'name': column.name, 'type': column.type.name});
    }
    target.add(i);
  }
  sheet['columns'] = stored;
  final types = [
    for (final c in stored) ColumnType.values.byName(c['type'] as String),
  ];
  final keyColumn = target[keyInFile];

  final byKey = <String, int>{};
  for (final r in db.select('SELECT rowid, c$keyColumn FROM $table')) {
    final key = normaliseKey(r.columnAt(1), types[keyColumn]);
    if (key.isNotEmpty) byKey[key] = r.columnAt(0) as int;
  }
  // Cells whose latest change was made in the app.
  final edited = <String>{};
  for (final r in db.select(
    'SELECT row, col, edit FROM changes WHERE sheet = ? AND col IS NOT NULL '
    'ORDER BY rowid',
    [table],
  )) {
    final cell = '$table/${r['row']}/${r['col']}';
    r['edit'] == 1 ? edited.add(cell) : edited.remove(cell);
  }

  final read = db.prepare('SELECT * FROM $table WHERE rowid = ?');
  final seen = <String>{};
  await for (final row in rows) {
    String raw(int i) => i < row.length ? row[i] : '';
    final key = normaliseKey(
      convertValue(
        raw(keyInFile),
        types[keyColumn],
        analysis.columns[keyInFile].dateOrder,
      ),
      types[keyColumn],
    );
    if (key.isEmpty || !seen.add(key)) {
      summary.skippedRows++;
      continue;
    }
    var id = byKey[key];
    final before = id == null ? null : read.select([id]).first.values;
    final values = <int, Object?>{};
    for (var i = 0; i < target.length; i++) {
      final at = target[i];
      final value = convertValue(
        raw(i),
        types[at],
        analysis.columns[i].dateOrder,
      );
      if (value == null && cleanValue(raw(i)) != null) {
        summary.unfit++;
        continue;
      }
      if (before != null && before[at] == value) continue;
      // The key matched, however it is spaced; keep it as it is.
      if (before != null && at == keyColumn) continue;
      values[at] = value;
    }
    if (before == null) {
      db.execute(
        'INSERT INTO $table (${[for (final at in values.keys) 'c$at'].join(', ')}) '
        'VALUES (${List.filled(values.length, '?').join(', ')})',
        [...values.values],
      );
      id = db.lastInsertRowId;
      logChange(db, table, id, null, null, null, byEdit: false);
      summary.added++;
      continue;
    }
    for (final MapEntry(key: at, :value) in values.entries) {
      final name = stored[at]['name'] as String;
      final cell = '$table/$id/$name';
      if (edited.contains(cell)) {
        summary.conflicts.add(
          Conflict(
            id: cell,
            sheet: sheet['name'] as String,
            key: key,
            column: name,
            mine: before[at],
            theirs: value,
          ),
        );
        if (!useFile.contains(cell)) continue;
      }
      db.execute('UPDATE $table SET c$at = ? WHERE rowid = ?', [value, id]);
      logChange(db, table, id!, name, before[at], value, byEdit: false);
      summary.changed++;
    }
  }
  read.close();
  summary.notInFile += byKey.keys.where((k) => !seen.contains(k)).length;
  sheet['rows'] =
      db.select('SELECT count(*) FROM $table').first.columnAt(0) as int;
}
