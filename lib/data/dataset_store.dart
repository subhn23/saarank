import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../core/chart_spec.dart';
import 'profile/column_type.dart';

class Dataset {
  Dataset(this.path, this.name, this.rows, this.columns);

  final String path;
  final String name;
  final int rows;
  final List<(String, ColumnType)> columns;

  List<List<Object?>> preview([int limit = 50]) {
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      return db
          .select('SELECT * FROM data LIMIT ?', [limit])
          .map((r) => r.values)
          .toList();
    } finally {
      db.close();
    }
  }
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
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      final meta = {
        for (final r in db.select('SELECT key, value FROM meta'))
          r['key'] as String: r['value'] as String,
      };
      return Dataset(path, meta['name']!, int.parse(meta['rows']!), [
        for (final c in jsonDecode(meta['columns']!) as List)
          (c['name'] as String, ColumnType.values.byName(c['type'] as String)),
      ]);
    } on SqliteException {
      return null; // Not one of ours, or damaged: leave it alone.
    } finally {
      db.close();
    }
  }

  void delete(Dataset dataset) => File(dataset.path).deleteSync();

  /// Null if none has been saved. Charts that cannot be read are dropped.
  List<ChartSpec>? readDashboard(Dataset dataset) {
    final db = sqlite3.open(dataset.path, mode: OpenMode.readOnly);
    try {
      final rows = db.select("SELECT value FROM meta WHERE key = 'dashboard'");
      if (rows.isEmpty) return null;
      final specs = <ChartSpec>[];
      for (final json in jsonDecode(rows.first['value'] as String) as List) {
        try {
          specs.add(ChartSpec.fromJson(json as Map<String, Object?>));
        } catch (_) {
          // Written by a newer version, or damaged.
        }
      }
      return specs;
    } finally {
      db.close();
    }
  }

  void writeDashboard(Dataset dataset, List<ChartSpec> specs) {
    final db = sqlite3.open(dataset.path);
    try {
      db.execute("INSERT OR REPLACE INTO meta VALUES ('dashboard', ?)", [
        jsonEncode([for (final s in specs) s.toJson()]),
      ]);
    } finally {
      db.close();
    }
  }
}
