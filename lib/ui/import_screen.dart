import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/dataset_store.dart';
import '../data/import/background.dart';
import '../data/import/importer.dart';
import '../data/profile/column_type.dart';
import 'common.dart';
import 'labels.dart';

final _isoStart = RegExp(r'^\d{4}-');

/// Reads the file, lets the user choose a sheet and correct column types, then
/// imports it.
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
  Analysis? _analysis;
  List<String> _sheets = const [];
  var _sheet = 0;
  String? _error;
  String? _busy;
  var _rows = 0;
  void Function()? _cancel;
  var _closed = false;

  @override
  void initState() {
    super.initState();
    _analyze();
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

  Future<void> _run(String label, Future<void> Function() work) async {
    setState(() {
      _busy = label;
      _error = null;
      _rows = 0;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      _cancel = null;
      if (mounted) setState(() => _busy = null);
    }
  }

  void _analyze() => _run('Reading', () async {
    _analysis = null;
    final task = await analyzeInBackground(
      widget.path,
      _progress,
      sheet: _sheet,
    );
    _track(task.cancel);
    final analysis = await task.result;
    if (analysis == null) return;
    _analysis = analysis;
    _sheets = analysis.sheets;
  });

  void _import() => _run('Importing', () async {
    final sheetName = _sheets.length > 1 ? ' – ${_sheets[_sheet]}' : '';
    final task = await importInBackground(
      widget.path,
      _analysis!,
      widget.store.newPath(),
      '${widget.fileName}$sheetName',
      _progress,
    );
    _track(task.cancel);
    if (await task.result == true && mounted) Navigator.of(context).pop();
  });

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final analysis = _analysis;
    return HindiFallback(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TopBar(
              title: widget.fileName,
              onBack: () => Navigator.of(context).pop(),
            ),
            if (_sheets.length > 1 && _busy != 'Importing')
              Padding(
                padding: const EdgeInsets.all(SuSpace.s4),
                child: SuDropdown<int>(
                  label: 'Sheet',
                  options: _sheets.asMap(),
                  value: _sheet,
                  onChanged: (i) {
                    if (i == _sheet || _busy != null) return;
                    _sheet = i;
                    _analyze();
                  },
                ),
              ),
            Expanded(
              child: _busy != null
                  ? _working(c, analysis)
                  : _error != null
                  ? SuEmptyState(
                      kind: SuEmptyKind.error,
                      title: 'Could not import',
                      message: _error,
                    )
                  : analysis == null
                  ? const SizedBox.shrink()
                  : _columns(c, analysis),
            ),
            if (analysis != null && _busy == null && _error == null)
              Padding(
                padding: const EdgeInsets.all(SuSpace.s4),
                child: SuButton(
                  label: 'Import',
                  icon: LucideIcons.check,
                  onPressed: _import,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _working(SuColors c, Analysis? analysis) => Center(
    child: Padding(
      padding: const EdgeInsets.all(SuSpace.s6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (analysis == null)
            const SuSpinner(size: 40)
          else
            SuProgressBar(value: _rows / analysis.rows),
          const SizedBox(height: SuSpace.s4),
          Text('$_busy… $_rows rows', style: SuType.subtle(c)),
          const SizedBox(height: SuSpace.s4),
          SuButton(
            label: 'Cancel',
            kind: SuButtonKind.tertiary,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );

  Widget _columns(SuColors c, Analysis a) => ListView.builder(
    itemCount: a.columns.length + 1,
    itemBuilder: (context, i) {
      if (i == 0) {
        final skipped = a.skippedRows;
        return Padding(
          padding: const EdgeInsets.all(SuSpace.s4),
          child: Text(
            '${a.rows} rows, ${a.columns.length} columns. '
            'Check the column types, then import.'
            '${skipped > 0 ? ' Skipped $skipped title row(s) above the header.' : ''}',
            style: SuType.subtle(c),
          ),
        );
      }
      return _column(c, a.columns[i - 1]);
    },
  );

  Widget _column(SuColors c, ColumnInfo column) {
    final blank = column.misfits[column.type] ?? 0;
    return Container(
      padding: const EdgeInsets.all(SuSpace.s4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(column.name, style: SuType.body(c)),
                Text(
                  [
                    '${roleLabel(column.role)} · e.g. ${column.samples.join(', ')}',
                    if (column.type == ColumnType.date &&
                        !column.samples.every(_isoStart.hasMatch))
                      column.dateOrder == DateOrder.dayFirst
                          ? 'Short dates read as day/month/year'
                          : 'Short dates read as month/day/year',
                    if (blank > 0) '$blank values do not fit and will be blank',
                  ].join('\n'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: SuType.subtle(c),
                ),
              ],
            ),
          ),
          const SizedBox(width: SuSpace.s4),
          SizedBox(
            width: 164,
            child: SuDropdown<ColumnType>(
              options: {for (final t in ColumnType.values) t: typeLabel(t)},
              value: column.type,
              onChanged: (t) => setState(() => column.type = t),
            ),
          ),
        ],
      ),
    );
  }
}
