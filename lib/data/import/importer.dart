import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../profile/column_type.dart';
import 'csv_reader.dart';

const maxColumns = 500;

typedef Progress = void Function(int rows);

class ColumnInfo {
  ColumnInfo({
    required this.name,
    required this.type,
    required this.dateOrder,
    this.samples = const [],
    this.misfits = const {},
  });

  final String name;
  ColumnType type;
  final DateOrder dateOrder;
  final List<String> samples;
  final Map<ColumnType, int> misfits;

  ColumnRole get role => roleFor(name, type);
}

class CsvAnalysis {
  CsvAnalysis(this.encoding, this.delimiter, this.columns, this.rows);

  final TextEncoding encoding;
  final String delimiter;
  final List<ColumnInfo> columns;
  final int rows;
}

List<String> _columnNames(List<String> header) {
  final seen = <String>{};
  return [
    for (var i = 0; i < header.length; i++)
      () {
        final base = header[i].trim().isEmpty
            ? 'Column ${i + 1}'
            : header[i].trim();
        var name = base;
        for (var n = 2; !seen.add(name.toLowerCase()); n++) {
          name = '$base ($n)';
        }
        return name;
      }(),
  ];
}

/// First pass: find the encoding, separator, column names and types.
Future<CsvAnalysis> analyzeCsv(File file, {Progress? onProgress}) async {
  final encoding = await detectEncoding(file);
  var sample = '';
  await for (final chunk in decodeFile(file, encoding)) {
    sample += chunk;
    if (sample.length > 4096) break;
  }
  final delimiter = detectDelimiter(sample);

  List<String>? names;
  var profilers = <ColumnProfiler>[];
  var rows = 0;
  await for (final row in readCsv(file, encoding, delimiter)) {
    if (names == null) {
      if (row.length > maxColumns) {
        throw const FormatException('The file has more than 500 columns.');
      }
      names = _columnNames(row);
      profilers = [for (final _ in names) ColumnProfiler()];
      continue;
    }
    for (var i = 0; i < names.length && i < row.length; i++) {
      profilers[i].add(row[i]);
    }
    if (++rows % 5000 == 0) onProgress?.call(rows);
  }
  if (names == null || rows == 0) {
    throw const FormatException('The file needs a header row and some data.');
  }
  return CsvAnalysis(encoding, delimiter, [
    for (var i = 0; i < names.length; i++)
      ColumnInfo(
        name: names[i],
        type: profilers[i].type,
        dateOrder: profilers[i].dateOrder,
        samples: profilers[i].samples,
        misfits: {
          for (final t in ColumnType.values) t: profilers[i].misfits(t),
        },
      ),
  ], rows);
}

/// Second pass: write the rows to a new SQLite file at [dbPath].
///
/// Columns are stored as c0, c1, ... so that names from the file never become
/// part of an SQL statement. The file appears only if the import succeeds.
Future<void> importCsv(
  File file,
  CsvAnalysis analysis,
  String dbPath,
  String datasetName, {
  Progress? onProgress,
}) async {
  final temp = File('$dbPath.tmp');
  if (temp.existsSync()) temp.deleteSync();
  final db = sqlite3.open(temp.path);
  var done = false;
  try {
    db.execute('PRAGMA journal_mode = OFF');
    db.execute('PRAGMA synchronous = OFF');
    final columns = analysis.columns;
    const sqlTypes = {
      ColumnType.integer: 'INTEGER',
      ColumnType.decimal: 'REAL',
      ColumnType.date: 'TEXT',
      ColumnType.text: 'TEXT',
    };
    db.execute(
      'CREATE TABLE data (${[for (var i = 0; i < columns.length; i++) 'c$i ${sqlTypes[columns[i].type]}'].join(', ')})',
    );
    db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
    db.execute('BEGIN');
    final insert = db.prepare(
      'INSERT INTO data VALUES (${List.filled(columns.length, '?').join(', ')})',
    );
    var header = true;
    var rows = 0;
    await for (final row in readCsv(
      file,
      analysis.encoding,
      analysis.delimiter,
    )) {
      if (header) {
        header = false;
        continue;
      }
      insert.execute([
        for (var i = 0; i < columns.length; i++)
          i < row.length
              ? convertValue(row[i], columns[i].type, columns[i].dateOrder)
              : null,
      ]);
      if (++rows % 5000 == 0) onProgress?.call(rows);
    }
    insert.close();
    final meta = {
      'name': datasetName,
      'rows': '$rows',
      'columns': jsonEncode([
        for (final c in columns) {'name': c.name, 'type': c.type.name},
      ]),
    };
    for (final e in meta.entries) {
      db.execute('INSERT INTO meta VALUES (?, ?)', [e.key, e.value]);
    }
    db.execute('COMMIT');
    done = true;
  } finally {
    db.close();
    if (!done && temp.existsSync()) temp.deleteSync();
  }
  temp.renameSync(dbPath);
}
