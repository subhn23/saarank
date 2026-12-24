import 'package:flutter/material.dart';

import '../data/dataset_store.dart';
import '../data/import/background.dart';
import '../data/import/importer.dart';
import '../data/profile/column_type.dart';
import 'labels.dart';

/// Reads the file, lets the user correct column types, then imports it.
class ImportScreen extends StatefulWidget {
  const ImportScreen({
    super.key,
    required this.store,
    required this.path,
    required this.fileName,
  });

  final DatasetStore store;
  final String path;
  final String fileName;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  CsvAnalysis? _analysis;
  String? _error;
  String? _busy = 'Reading';
  var _rows = 0;
  void Function()? _cancel;
  var _closed = false;

  @override
  void initState() {
    super.initState();
    _run(() async {
      final task = await analyzeInBackground(widget.path, _progress);
      _track(task.cancel);
      final analysis = await task.result;
      if (mounted) setState(() => _analysis = analysis);
    });
  }

  @override
  void dispose() {
    _closed = true;
    _cancel?.call();
    super.dispose();
  }

  void _track(void Function() cancel) {
    _closed ? cancel() : _cancel = cancel;
  }

  void _progress(int rows) {
    if (mounted) setState(() => _rows = rows);
  }

  Future<void> _run(Future<void> Function() work) async {
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      _cancel = null;
      if (mounted) setState(() => _busy = null);
    }
  }

  void _import() {
    setState(() {
      _busy = 'Importing';
      _rows = 0;
    });
    _run(() async {
      final task = await importInBackground(
        widget.path,
        _analysis!,
        widget.store.newPath(),
        widget.fileName,
        _progress,
      );
      _track(task.cancel);
      if (await task.result == true && mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final analysis = _analysis;
    final Widget body;
    if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    } else if (_busy != null || analysis == null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              value: analysis == null ? null : _rows / analysis.rows,
            ),
            const SizedBox(height: 16),
            Text('${_busy ?? 'Reading'}… $_rows rows'),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: analysis.columns.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return ListTile(
              title: Text(
                '${analysis.rows} rows, ${analysis.columns.length} columns',
              ),
              subtitle: const Text('Check the column types, then import.'),
            );
          }
          return _column(analysis.columns[i - 1]);
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.fileName)),
      body: body,
      floatingActionButton: analysis != null && _busy == null && _error == null
          ? FloatingActionButton.extended(
              onPressed: _import,
              icon: const Icon(Icons.check),
              label: const Text('Import'),
            )
          : null,
    );
  }

  Widget _column(ColumnInfo c) {
    final blank = c.misfits[c.type] ?? 0;
    return ListTile(
      title: Text(c.name),
      subtitle: Text(
        [
          '${roleLabel(c.role)} · e.g. ${c.samples.join(', ')}',
          if (c.type == ColumnType.date)
            c.dateOrder == DateOrder.dayFirst
                ? 'Short dates read as day/month/year'
                : 'Short dates read as month/day/year',
          if (blank > 0) '$blank values do not fit and will be blank',
        ].join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: DropdownButton<ColumnType>(
        value: c.type,
        onChanged: (t) => setState(() => c.type = t!),
        items: [
          for (final t in ColumnType.values)
            DropdownMenuItem(value: t, child: Text(typeLabel(t))),
        ],
      ),
    );
  }
}
