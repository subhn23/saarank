import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/dataset_store.dart';
import '../platform/files.dart';
import 'common.dart';
import 'dataset_view.dart';
import 'import_screen.dart';

/// Imported files. Two panes on wide screens, one at a time on phones.
class DataPage extends StatefulWidget {
  const DataPage({super.key, required this.store});

  final DatasetStore store;

  @override
  State<DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<DataPage> {
  late var _datasets = widget.store.list();
  String? _openPath;
  var _query = '';
  var _picking = false;

  Dataset? get _open => _datasets.where((d) => d.path == _openPath).firstOrNull;

  void _refresh() => setState(() => _datasets = widget.store.list());

  Future<void> _import() async {
    setState(() => _picking = true);
    try {
      final file = await pickFile();
      if (file == null || !mounted) return;
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => ImportScreen(
            store: widget.store,
            path: file.path,
            fileName: file.name,
          ),
        ),
      );
      if (mounted) _refresh();
    } catch (_) {
      if (mounted) {
        showSuToast(
          context,
          'Could not open that file.',
          status: SuStatus.error,
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _delete(Dataset dataset) async {
    final yes = await showSuDialog<bool>(
      context,
      builder: (ctx) => SuDialog(
        title: 'Delete dataset?',
        actions: [
          SuButton(
            label: 'Cancel',
            kind: SuButtonKind.secondary,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          SuButton(
            label: 'Delete',
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
        child: Text(
          '"${dataset.name}" will be removed from this app. '
          'Your original file is not touched.',
        ),
      ),
    );
    if (yes != true || !mounted) return;
    widget.store.delete(dataset);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    return PopScope(
      canPop: open == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _openPath = null);
      },
      child: SuTwoPane(
        showDetail: open != null,
        list: _list(),
        emptyDetail: Center(
          child: Text(
            'Select a dataset',
            style: SuType.subtle(SuTheme.of(context)),
          ),
        ),
        detail: open == null
            ? const SizedBox.shrink()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TopBar(
                    title: open.name,
                    onBack: () => setState(() => _openPath = null),
                  ),
                  Expanded(
                    child: DatasetView(
                      key: ValueKey(open.path),
                      dataset: open,
                      onDelete: () => _delete(open),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _list() {
    final shown = [
      for (final d in _datasets)
        if (d.name.toLowerCase().contains(_query.toLowerCase())) d,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TopBar(title: 'Data'),
        Expanded(
          child: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(SuSpace.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_datasets.isNotEmpty) ...[
                      SuSearchField(
                        label: 'Search datasets',
                        onChanged: (v) => setState(() => _query = v),
                      ),
                      const SizedBox(height: SuSpace.s3),
                    ],
                    SuButton(
                      label: 'Import file',
                      icon: LucideIcons.plus,
                      onPressed: _picking ? null : _import,
                    ),
                  ],
                ),
              ),
              if (_datasets.isEmpty)
                const SuEmptyState(
                  icon: LucideIcons.fileSpreadsheet,
                  title: "Your data's essence, offline.",
                  message: 'Import a CSV or Excel file to begin.',
                ),
              for (final d in shown)
                SuListTile(
                  leading: SuAvatar(name: d.name),
                  title: d.name,
                  subtitle: '${d.rows} rows, ${d.columns.length} columns',
                  selected: d.path == _openPath,
                  onTap: () => setState(() => _openPath = d.path),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
