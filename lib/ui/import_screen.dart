import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/dataset_store.dart';
import '../data/import/importer.dart';
import '../data/profile/column_type.dart';
import '../state/import_cubit.dart';
import 'common.dart';
import 'labels.dart';

final _isoStart = RegExp(r'^\d{4}-');

/// Shows the progress of an import and lets the user adjust it.
class ImportScreen extends StatelessWidget {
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
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => ImportCubit(store: store, path: path, fileName: fileName),
    child: HindiFallback(
      child: SafeArea(
        child: BlocConsumer<ImportCubit, ImportState>(
          listenWhen: (_, s) => s.stage == ImportStage.done,
          listener: (context, _) => Navigator.of(context).pop(),
          builder: _page,
        ),
      ),
    ),
  );

  Widget _page(BuildContext context, ImportState state) {
    final c = SuTheme.of(context);
    final cubit = context.read<ImportCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TopBar(title: fileName, onBack: () => Navigator.of(context).pop()),
        if (state.sheets.length > 1 && state.stage == ImportStage.review)
          Padding(
            padding: const EdgeInsets.all(SuSpace.s4),
            child: SuDropdown<int>(
              label: 'Sheet',
              options: {
                for (final (i, a) in state.sheets.indexed) i: a.sheetName,
              },
              value: state.sheet,
              onChanged: cubit.selectSheet,
            ),
          ),
        Expanded(
          child: switch (state.stage) {
            ImportStage.reading ||
            ImportStage.importing => _working(context, c, state),
            ImportStage.failed => SuEmptyState(
              kind: SuEmptyKind.error,
              title: 'Could not import',
              message: state.error,
            ),
            ImportStage.review => _columns(cubit, c, state),
            ImportStage.done => const SizedBox.shrink(),
          },
        ),
        if (state.stage == ImportStage.review)
          Padding(
            padding: const EdgeInsets.all(SuSpace.s4),
            child: SuButton(
              label: state.sheets.length > 1
                  ? 'Import ${state.sheets.length} sheets'
                  : 'Import',
              icon: LucideIcons.check,
              onPressed: cubit.import,
            ),
          ),
      ],
    );
  }

  Widget _working(
    BuildContext context,
    SuColors c,
    ImportState state,
  ) => Center(
    child: Padding(
      padding: const EdgeInsets.all(SuSpace.s6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.stage == ImportStage.reading)
            const SuSpinner(size: 40)
          else
            SuProgressBar(value: state.rows / state.totalRows),
          const SizedBox(height: SuSpace.s4),
          Text(
            '${state.stage == ImportStage.reading ? 'Reading' : 'Importing'}… ${state.rows} rows',
            style: SuType.subtle(c),
          ),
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

  Widget _columns(ImportCubit cubit, SuColors c, ImportState state) {
    final a = state.sheets[state.sheet];
    final types = state.types[state.sheet];
    return ListView.builder(
      key: ValueKey(state.sheet),
      itemCount: a.columns.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          final skipped = a.skippedRows;
          return Padding(
            padding: const EdgeInsets.all(SuSpace.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${a.rows} rows, ${a.columns.length} columns. '
                  'Check the column types, then import.'
                  '${skipped > 0 ? ' Skipped $skipped title row(s) above the header.' : ''}',
                  style: SuType.subtle(c),
                ),
                const SizedBox(height: SuSpace.s4),
                SuDropdown<int>(
                  label: 'Key column, to match rows in a newer file',
                  options: {
                    -1: 'None',
                    for (final (i, column) in a.columns.indexed)
                      if (column.unique) i: column.name,
                  },
                  value: state.keys[state.sheet] ?? -1,
                  onChanged: (i) => cubit.setKey(i < 0 ? null : i),
                ),
              ],
            ),
          );
        }
        return _column(cubit, c, a.columns[i - 1], i - 1, types[i - 1]);
      },
    );
  }

  Widget _column(
    ImportCubit cubit,
    SuColors c,
    ColumnInfo column,
    int index,
    ColumnType type,
  ) {
    final blank = column.misfits[type] ?? 0;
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
                    '${roleLabel(roleFor(column.name, type))} · e.g. ${column.samples.join(', ')}',
                    if (type == ColumnType.date &&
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
              value: type,
              onChanged: (t) => cubit.setType(index, t),
            ),
          ),
        ],
      ),
    );
  }
}
