import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../profile/column_type.dart';
import 'csv_reader.dart';
import 'xls_reader.dart';
import 'xlsx_reader.dart';
import '../db.dart';

const maxColumns = 500;

typedef Progress = void Function(int rows);

class ColumnInfo {
  ColumnInfo({
    required this.name,
    required this.type,
    required this.dateOrder,
    this.samples = const [],
    this.misfits = const {},
    this.unique = false,
  });

  /// Every row has its own value, so this column could identify rows.
  final bool unique;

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

class XlsSource extends TableSource {
  const XlsSource(this.sheet);
  final String sheet;

  @override
  Stream<List<String>> rows(File file) =>
      readXlsSheet(file, sheet, maxColumns: maxColumns);
}

class Analysis {
  Analysis(
    this.source,
    this.columns,
    this.rows, {
    this.skippedRows = 0,
    this.sheets = const [],
    this.sheet = 0,
    this.key,
  });

  /// The column suggested for matching rows when the file is updated.
  int? key;

  String get sheetName => sheets.isEmpty ? '' : sheets[sheet];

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

Future<List<int>> _head(File file) =>
    file.openRead(0, 8).fold<List<int>>([], (a, b) => a..addAll(b));

/// First pass: find the format, column names and types. [sheet] picks a sheet
/// of a workbook.
Future<Analysis> analyzeFile(
  File file, {
  int sheet = 0,
  Progress? onProgress,
}) async {
  final TableSource source;
  var sheets = <String>[];
  final head = await _head(file);
  if (head.length >= 2 && head[0] == 0xD0 && head[1] == 0xCF) {
    sheets = await xlsSheets(file);
    source = XlsSource(sheets[sheet]);
  } else if (head.length >= 2 && head[0] == 0x50 && head[1] == 0x4B) {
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
    throw const _NoData('The file needs a header row and some data.');
  }
  final unique = _columnNames(names);
  final analysis = Analysis(
    source,
    [
      for (var i = 0; i < unique.length; i++)
        ColumnInfo(
          name: unique[i],
          type: profilers[i].type,
          dateOrder: profilers[i].dateOrder,
          samples: profilers[i].samples,
          unique: profilers[i].unique(rows),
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
  // Only a code is suggested: a serial number is unique too, but shifts when
  // rows are added, so the user has to choose that deliberately.
  final code = analysis.columns.indexWhere(
    (c) => c.type == ColumnType.code && c.unique,
  );
  if (code >= 0) analysis.key = code;
  return analysis;
}

class _NoData extends FormatException {
  const _NoData(super.message);
}

/// Every sheet that has data; a CSV file is one sheet.
Future<List<Analysis>> analyzeSheets(File file, {Progress? onProgress}) async {
  final found = <Analysis>[];
  var done = 0, count = 1;
  _NoData? empty;
  for (var sheet = 0; sheet < count; sheet++) {
    try {
      final a = await analyzeFile(
        file,
        sheet: sheet,
        onProgress: (rows) => onProgress?.call(done + rows),
      );
      found.add(a);
      done += a.rows;
      count = a.sheets.length;
    } on _NoData catch (e) {
      empty = e;
      // An empty first sheet hides how many there are.
      if (count == 1) count = await _sheetCount(file);
    }
  }
  if (found.isEmpty) throw empty!;
  return found;
}

Future<int> _sheetCount(File file) async {
  final head = await _head(file);
  if (head.length < 2) return 1;
  if (head[0] == 0xD0) return (await xlsSheets(file)).length;
  if (head[0] == 0x50) return (await readWorkbook(file)).sheets.length;
  return 1;
}

/// Second pass: write one sheet to a new SQLite file at [dbPath].
Future<void> importTable(
  File file,
  Analysis analysis,
  String dbPath,
  String datasetName, {
  Progress? onProgress,
}) =>
    importTables(file, [analysis], dbPath, datasetName, onProgress: onProgress);

const _sqlTypes = {
  ColumnType.integer: 'INTEGER',
  ColumnType.decimal: 'REAL',
  ColumnType.date: 'TEXT',
  ColumnType.text: 'TEXT',
  ColumnType.code: 'TEXT',
  ColumnType.boolean: 'TEXT',
};

/// Writes each sheet to its own table of a new SQLite file at [dbPath].
///
/// Columns are stored as c0, c1, ... so that names from the file never become
/// part of an SQL statement. The file appears only if the import succeeds.
Future<void> importTables(
  File file,
  List<Analysis> sheets,
  String dbPath,
  String datasetName, {
  Progress? onProgress,
}) async {
  final temp = File('$dbPath.tmp');
  if (temp.existsSync()) temp.deleteSync();
  final db = openDatabase(temp.path);
  var done = false;
  try {
    db.execute('PRAGMA journal_mode = OFF');
    db.execute('PRAGMA synchronous = OFF');
    db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
    db.execute('BEGIN');
    var total = 0;
    final described = <Map<String, Object?>>[];
    for (var s = 0; s < sheets.length; s++) {
      final analysis = sheets[s];
      final table = s == 0 ? 'data' : 'data${s + 1}';
      final columns = analysis.columns;
      db.execute(
        'CREATE TABLE $table (${[for (var i = 0; i < columns.length; i++) 'c$i ${_sqlTypes[columns[i].type]}'].join(', ')})',
      );
      final insert = db.prepare(
        'INSERT INTO $table VALUES (${List.filled(columns.length, '?').join(', ')})',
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
        if (++rows % 5000 == 0) onProgress?.call(total + rows);
      }
      insert.close();
      total += rows;
      final key = analysis.key;
      described.add({
        'name': analysis.sheetName,
        'table': table,
        'rows': rows,
        'columns': [
          for (final c in columns) {'name': c.name, 'type': c.type.name},
        ],
        'key': ?(key != null && _identifies(db, table, key, columns[key].type)
            ? columns[key].name
            : null),
      });
    }
    final meta = {'name': datasetName, 'sheets': jsonEncode(described)};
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

/// Whether column [i] has a different, non-blank value on every row.
bool _identifies(Database db, String table, int i, ColumnType type) {
  final seen = <String>{};
  for (final r in db.select('SELECT c$i FROM $table')) {
    final key = normaliseKey(r.columnAt(0), type);
    if (key.isEmpty || !seen.add(key)) return false;
  }
  return true;
}
