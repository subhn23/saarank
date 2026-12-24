import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/dataset_store.dart';
import '../state/ask_cubit.dart';
import '../state/dashboard_cubit.dart';
import '../state/datasets_cubit.dart';
import '../state/rows_cubit.dart';
import 'dashboard_view.dart';
import 'rows_view.dart';

enum _View { dashboard, rows }

/// The dashboard of a dataset, or its rows.
class DatasetView extends StatefulWidget {
  const DatasetView({
    super.key,
    required this.dataset,
    required this.onDelete,
    required this.onUpdate,
  });

  final Dataset dataset;
  final VoidCallback onDelete;
  final VoidCallback onUpdate;

  @override
  State<DatasetView> createState() => _DatasetViewState();
}

class _DatasetViewState extends State<DatasetView> {
  var _view = _View.dashboard;
  var _sheet = 0;

  @override
  Widget build(BuildContext context) {
    final sheets = widget.dataset.sheets;
    final dataset = sheets.length > 1 ? sheets[_sheet] : widget.dataset;
    // A different sheet starts with its own dashboard, search and questions.
    return MultiBlocProvider(
      key: ValueKey(dataset.table),
      providers: [
        BlocProvider(
          create: (context) => DashboardCubit(
            store: context.read<DatasetsCubit>().store,
            dataset: dataset,
          ),
        ),
        BlocProvider(create: (_) => AskCubit(dataset)),
        BlocProvider(
          create: (context) => RowsCubit(
            store: context.read<DatasetsCubit>().store,
            dataset: dataset,
          ),
        ),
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
                  icon: LucideIcons.refreshCw,
                  semanticLabel: 'Update from a newer file',
                  onPressed: widget.onUpdate,
                ),
                SuIconButton(
                  icon: LucideIcons.trash2,
                  semanticLabel: 'Delete dataset',
                  onPressed: widget.onDelete,
                ),
              ],
            ),
          ),
          if (sheets.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SuSpace.s4,
                0,
                SuSpace.s4,
                SuSpace.s3,
              ),
              child: SuDropdown<int>(
                options: {for (final (i, s) in sheets.indexed) i: s.sheet},
                value: _sheet,
                onChanged: (i) => setState(() => _sheet = i),
              ),
            ),
          // Both stay built, so the scroll position survives a look at the rows.
          Expanded(
            child: IndexedStack(
              index: _view.index,
              sizing: StackFit.expand,
              children: [
                const DashboardView(),
                Builder(
                  builder: (context) => RowsView(
                    onChanged: () {
                      context.read<DashboardCubit>().recalculate();
                      context.read<AskCubit>().forget();
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
