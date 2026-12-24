import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../core/chart_spec.dart';
import 'profile/column_type.dart';
import 'query/search.dart';
import 'db.dart';

/// One sheet of an imported file.
class Dataset {
  Dataset(
    this.path,
    this.name,
    this.rows,
    this.columns, {
    this.table = 'data',
    this.sheet = '',
    this.key,
  });

  final String path;
  final String name;
  final int rows;
  final List<(String, ColumnType)> columns;

  /// The table holding this sheet, and the sheet's name in the file.
  final String table;
  final String sheet;

  /// The column rows are matched by when the file is updated.
  final String? key;

  /// All sheets of the same file, this one among them.
  List<Dataset> sheets = const [];

  /// Sheets whose rows can be matched to this one's.
  List<Dataset> get linkable => key == null
      ? const []
      : [
          for (final s in sheets)
            if (s.table != table && s.key != null) s,
        ];

  /// How to show the sheet called [name] beside this one, if that is possible.
  Link? linkTo(String? name) {
    final other = linkable.where((s) => s.sheet == name).firstOrNull;
    if (other == null) return null;
    final mine = columns.indexWhere((c) => c.$1 == key);
    final theirs = other.columns.indexWhere((c) => c.$1 == other.key);
    if (mine < 0 || theirs < 0) return null;
    final stored = [
      for (var i = 0; i < other.columns.length; i++)
        if (i != theirs) i,
    ];
    return Link(
      table: other.table,
      key: mine,
      otherKey: theirs,
      stored: stored,
      columns: [
        for (final i in stored)
          ('${other.sheet} · ${other.columns[i].$1}', other.columns[i].$2),
      ],
      spaceless:
          columns[mine].$2 == ColumnType.code ||
          other.columns[theirs].$2 == ColumnType.code,
    );
  }

  /// Keeps each sheet's dashboard and views apart.
  String metaKey(String name) => '$name${table.substring(4)}';
}

// Table names go into SQL, so only ones the importer makes are accepted.
final _tableName = RegExp(r'^data\d*$');

/// A named set of charts over one sheet.
class Dashboard {
  const Dashboard(this.name, this.charts);

  final String name;
  final List<ChartSpec> charts;
}

/// One SQLite file per imported dataset.
class DatasetStore {
  DatasetStore(this.directory);

  final Directory directory;

  String newPath() =>
      '${directory.path}/${DateTime.now().microsecondsSinceEpoch}.db';

  List<Dataset> list() {
    if (!directory.existsSync()) directory.createSync(recursive: true);
    final files = [
      for (final f in directory.listSync())
        if (f.path.endsWith('.db')) f.path,
    ]..sort((a, b) => b.compareTo(a));
    return [for (final path in files) ?_open(path)];
  }

  Dataset? _open(String path) {
    final db = openDatabase(path, mode: OpenMode.readOnly);
    try {
      final meta = {
        for (final r in db.select('SELECT key, value FROM meta'))
          r['key'] as String: r['value'] as String,
      };
      final name = meta['name']!;
      final described = meta['sheets'] == null
          // Imported before a file could have several sheets.
          ? [
              {
                'name': '',
                'table': 'data',
                'rows': int.parse(meta['rows']!),
                'columns': jsonDecode(meta['columns']!),
              },
            ]
          : jsonDecode(meta['sheets']!) as List;
      final sheets = [
        for (final s in described.cast<Map<String, Object?>>())
          if (_tableName.hasMatch(s['table'] as String))
            Dataset(
              path,
              name,
              s['rows'] as int,
              [
                for (final c in s['columns'] as List)
                  (
                    (c as Map)['name'] as String,
                    ColumnType.values.byName(c['type'] as String),
                  ),
              ],
              table: s['table'] as String,
              sheet: s['name'] as String,
              key: s['key'] as String?,
            ),
      ];
      for (final s in sheets) {
        s.sheets = sheets;
      }
      return sheets.firstOrNull;
    } on SqliteException {
      return null; // Not one of ours, or damaged: leave it alone.
    } finally {
      db.close();
    }
  }

  /// Saved searches by name, in the order they were made.
  Map<String, RowQuery> readViews(Dataset dataset) {
    final db = openDatabase(dataset.path, mode: OpenMode.readOnly);
    try {
      final rows = db.select('SELECT value FROM meta WHERE key = ?', [
        dataset.metaKey('views'),
      ]);
      if (rows.isEmpty) return {};
      final json = jsonDecode(rows.first['value'] as String);
      return {
        for (final e in (json as Map<String, Object?>).entries)
          e.key: RowQuery.fromJson(e.value as Map<String, Object?>),
      };
    } finally {
      db.close();
    }
  }

  void writeViews(Dataset dataset, Map<String, RowQuery> views) => _writeMeta(
    dataset,
    dataset.metaKey('views'),
    {for (final e in views.entries) e.key: e.value.toJson()},
  );

  void _writeMeta(Dataset dataset, String key, Object value) {
    final db = openDatabase(dataset.path);
    try {
      db.execute('INSERT OR REPLACE INTO meta VALUES (?, ?)', [
        key,
        jsonEncode(value),
      ]);
    } finally {
      db.close();
    }
  }

  void delete(Dataset dataset) => File(dataset.path).deleteSync();

  /// Null if none has been saved. Charts that cannot be read are dropped.
  List<Dashboard>? readDashboards(Dataset dataset) {
    final db = openDatabase(dataset.path, mode: OpenMode.readOnly);
    try {
      Object? read(String key) {
        final rows = db.select('SELECT value FROM meta WHERE key = ?', [
          dataset.metaKey(key),
        ]);
        return rows.isEmpty ? null : jsonDecode(rows.first['value'] as String);
      }

      final saved = read('dashboards');
      if (saved != null) {
        return [
          for (final d in (saved as List).cast<Map<String, Object?>>())
            Dashboard(d['name'] as String, _specs(d['charts'] as List)),
        ];
      }
      // Saved before a dataset could have several.
      final single = read('dashboard');
      return single == null
          ? null
          : [Dashboard('Overview', _specs(single as List))];
    } finally {
      db.close();
    }
  }

  static List<ChartSpec> _specs(List<Object?> saved) {
    final specs = <ChartSpec>[];
    for (final json in saved) {
      try {
        specs.add(ChartSpec.fromJson(json as Map<String, Object?>));
      } catch (_) {
        // Written by a newer version, or damaged.
      }
    }
    return specs;
  }

  void writeDashboards(Dataset dataset, List<Dashboard> dashboards) =>
      _writeMeta(dataset, dataset.metaKey('dashboards'), [
        for (final d in dashboards)
          {
            'name': d.name,
            'charts': [for (final s in d.charts) s.toJson()],
          },
      ]);
}
