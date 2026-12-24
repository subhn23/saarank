import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/dataset_store.dart';
import '../platform/files.dart';
import '../state/datasets_cubit.dart';
import 'common.dart';
import 'dataset_view.dart';
import 'import_screen.dart';
import 'update_screen.dart';

/// Imported files. Two panes on wide screens, one at a time on phones.
class DataPage extends StatefulWidget {
  const DataPage({super.key});

  @override
  State<DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<DataPage> {
  /// Stops a second file picker opening; nothing else needs to know.
  var _picking = false;

  Future<void> _import() async {
    final datasets = context.read<DatasetsCubit>();
    setState(() => _picking = true);
    String? picked;
    try {
      final file = await pickFile();
      picked = file?.path;
      if (file == null || !mounted) return;
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => ImportScreen(
            store: datasets.store,
            path: file.path,
            fileName: file.name,
          ),
        ),
      );
      if (!datasets.isClosed) datasets.reload();
    } catch (_) {
      if (mounted) {
        showSuToast(
          context,
          'Could not open that file.',
          status: SuStatus.error,
        );
      }
    } finally {
      if (picked != null) discardPicked(picked);
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _update(Dataset dataset) async {
    final datasets = context.read<DatasetsCubit>();
    if (_picking) return;
    setState(() => _picking = true);
    String? picked;
    try {
      final file = await pickFile();
      picked = file?.path;
      if (file == null || !mounted) return;
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => UpdateScreen(
            file: file.path,
            fileName: file.name,
            dbPath: dataset.path,
          ),
        ),
      );
      if (!datasets.isClosed) datasets.reload();
    } catch (_) {
      if (mounted) {
        showSuToast(
          context,
          'Could not open that file.',
          status: SuStatus.error,
        );
      }
    } finally {
      if (picked != null) discardPicked(picked);
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _delete(Dataset dataset) async {
    final datasets = context.read<DatasetsCubit>();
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
    if (yes == true) datasets.delete(dataset);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<DatasetsCubit>();
    final open = cubit.state.open;
    return PopScope(
      canPop: open == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) cubit.closeDataset();
      },
      child: SuTwoPane(
        showDetail: open != null,
        list: _list(cubit),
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
                  TopBar(title: open.name, onBack: cubit.closeDataset),
                  Expanded(
                    child: DatasetView(
                      key: ValueKey((open.path, cubit.state.revision)),
                      dataset: open,
                      onDelete: () => _delete(open),
                      onUpdate: () => _update(open),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _list(DatasetsCubit cubit) {
    final DatasetsState(:datasets, :shown, :openPath) = cubit.state;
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
                    if (datasets.isNotEmpty) ...[
                      SuSearchField(
                        label: 'Search datasets',
                        onChanged: cubit.search,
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
              if (datasets.isEmpty)
                const SuEmptyState(
                  icon: LucideIcons.fileSpreadsheet,
                  title: "Your data's essence, offline.",
                  message: 'Import a CSV or Excel file to begin.',
                ),
              for (final d in shown)
                SuListTile(
                  leading: SuAvatar(name: d.name),
                  title: d.name,
                  subtitle: d.sheets.length > 1
                      ? '${d.sheets.length} sheets, '
                            '${d.sheets.fold(0, (n, s) => n + s.rows)} rows'
                      : '${d.rows} rows, ${d.columns.length} columns',
                  selected: d.path == openPath,
                  onTap: () => cubit.openDataset(d.path),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
