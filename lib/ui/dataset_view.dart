import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/dataset_store.dart';
import '../state/ask_cubit.dart';
import '../state/dashboard_cubit.dart';
import '../state/datasets_cubit.dart';
import 'dashboard_view.dart';
import 'labels.dart';

enum _View { dashboard, rows }

/// The dashboard of a dataset, or its first rows.
class DatasetView extends StatefulWidget {
  const DatasetView({super.key, required this.dataset, required this.onDelete});

  final Dataset dataset;
  final VoidCallback onDelete;

  @override
  State<DatasetView> createState() => _DatasetViewState();
}

class _DatasetViewState extends State<DatasetView> {
  late final _rows = widget.dataset.preview();
  var _view = _View.dashboard;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) => DashboardCubit(
            store: context.read<DatasetsCubit>().store,
            dataset: widget.dataset,
          ),
        ),
        BlocProvider(create: (_) => AskCubit(widget.dataset)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SuSpace.s4,
              SuSpace.s3,
              SuSpace.s2,
              SuSpace.s3,
            ),
            child: Row(
              children: [
                SuSegmented<_View>(
                  options: const {
                    _View.dashboard: 'Dashboard',
                    _View.rows: 'Rows',
                  },
                  value: _view,
                  onChanged: (v) => setState(() => _view = v),
                ),
                const Spacer(),
                SuIconButton(
                  icon: LucideIcons.trash2,
                  semanticLabel: 'Delete dataset',
                  onPressed: widget.onDelete,
                ),
              ],
            ),
          ),
          // Both stay built, so the scroll position survives a look at the rows.
          Expanded(
            child: IndexedStack(
              index: _view.index,
              sizing: StackFit.expand,
              children: [const DashboardView(), _table(context)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _table(BuildContext context) {
    final c = SuTheme.of(context);
    final d = widget.dataset;
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(SuSpace.s4),
          child: Text(
            'First ${_rows.length} of ${d.rows} rows',
            style: SuType.subtle(c),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: d.columns.length * 148,
            child: SuDataTable(
              columns: [
                for (final (name, type) in d.columns)
                  '$name\n${typeLabel(type)}',
              ],
              rows: [
                for (final row in _rows) [for (final v in row) '${v ?? ''}'],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
