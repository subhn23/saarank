import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../profile/column_type.dart';
import 'csv_reader.dart';
import 'xlsx_reader.dart';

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

/// Where rows come from. Sent between isolates, so it holds only plain data.
sealed class TableSource {
  const TableSource();
  Stream<List<String>> rows(File file);
}

class CsvSource extends TableSource {
  const CsvSource(this.encoding, this.delimiter);
  final TextEncoding encoding;
  final String delimiter;

  @override
  Stream<List<String>> rows(File file) => readCsv(file, encoding, delimiter);
}

class XlsxSource extends TableSource {
  const XlsxSource(this.entry, {required this.date1904});
  final String entry;
  final bool date1904;

  @override
  Stream<List<String>> rows(File file) =>
      readSheet(file, entry, date1904: date1904, maxColumns: maxColumns);
}

class Analysis {
  Analysis(
    this.source,
    this.columns,
    this.rows, {
    this.skippedRows = 0,
    this.sheets = const [],
    this.sheet = 0,
  });

  final TableSource source;
  final List<ColumnInfo> columns;
  final int rows;

  /// Title rows above the header.
  final int skippedRows;

  /// Sheet names of a workbook; empty for CSV.
  final List<String> sheets;
  final int sheet;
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

const _headerSearch = 10;

/// Title rows ("Monthly report") often sit above the header. The header is the
/// first of the opening rows with at least two values.
int _headerRow(List<List<String>> opening) {
  final i = opening.indexWhere(
    (r) => r.where((v) => v.trim().isNotEmpty).length >= 2,
  );
  return i < 0 ? 0 : i;
}

Future<bool> _isZip(File file) async {
  final head = await file
      .openRead(0, 8)
      .fold<List<int>>([], (a, b) => a..addAll(b));
  if (head.length >= 2 && head[0] == 0xD0 && head[1] == 0xCF) {
    throw const FormatException(
      'Old .xls and password-protected files are not supported. '
      'Save it as .xlsx without a password and try again.',
    );
  }
  return head.length >= 2 && head[0] == 0x50 && head[1] == 0x4B;
}

/// First pass: find the format, column names and types. [sheet] picks a sheet
/// of a workbook.
Future<Analysis> analyzeFile(
  File file, {
  int sheet = 0,
  Progress? onProgress,
}) async {
  final TableSource source;
  var sheets = <String>[];
  if (await _isZip(file)) {
    final book = await readWorkbook(file);
    sheets = [for (final s in book.sheets) s.name];
    source = XlsxSource(book.sheets[sheet].entry, date1904: book.date1904);
  } else {
    final encoding = await detectEncoding(file);
    var sample = '';
    await for (final chunk in decodeFile(file, encoding)) {
      sample += chunk;
      if (sample.length > 4096) break;
    }
    source = CsvSource(encoding, detectDelimiter(sample));
  }

  final names = <String>[];
  final profilers = <ColumnProfiler>[];
  final opening = <List<String>>[];
  var rows = 0, skipped = 0;
  var started = false;

  void widen(int width) {
    if (width > maxColumns) {
      throw const FormatException('The file has more than 500 columns.');
    }
    while (names.length < width) {
      names.add('');
      profilers.add(ColumnProfiler());
    }
  }

  void addRow(List<String> row) {
    for (var i = 0; i < row.length; i++) {
      if (i >= names.length) {
        // A value with no heading still gets a column.
        if (row[i].trim().isEmpty) continue;
        widen(i + 1);
      }
      profilers[i].add(row[i]);
    }
    if (++rows % 5000 == 0) onProgress?.call(rows);
  }

  void start() {
    started = true;
    if (opening.isEmpty) return;
    skipped = _headerRow(opening);
    final header = opening[skipped];
    widen(header.length);
    names.setAll(0, header);
    opening.skip(skipped + 1).forEach(addRow);
  }

  await for (final row in source.rows(file)) {
    if (started) {
      addRow(row);
    } else {
      opening.add(row);
      if (opening.length == _headerSearch) start();
    }
  }
  if (!started) start();
  if (rows == 0) {
    throw const FormatException('The file needs a header row and some data.');
  }
  final unique = _columnNames(names);
  return Analysis(
    source,
    [
      for (var i = 0; i < unique.length; i++)
        ColumnInfo(
          name: unique[i],
          type: profilers[i].type,
          dateOrder: profilers[i].dateOrder,
          samples: profilers[i].samples,
          misfits: {
            for (final t in ColumnType.values) t: profilers[i].misfits(t),
          },
        ),
    ],
    rows,
    skippedRows: skipped,
    sheets: sheets,
    sheet: sheet,
  );
}

/// Second pass: write the rows to a new SQLite file at [dbPath].
///
/// Columns are stored as c0, c1, ... so that names from the file never become
/// part of an SQL statement. The file appears only if the import succeeds.
Future<void> importTable(
  File file,
  Analysis analysis,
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
    var skip = analysis.skippedRows + 1; // title rows and the header
    var rows = 0;
    await for (final row in analysis.source.rows(file)) {
      if (skip > 0) {
        skip--;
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
