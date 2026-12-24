import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/dataset_store.dart';
import 'labels.dart';

/// The first rows of a dataset. Charts join this in the next milestone.
class DatasetView extends StatefulWidget {
  const DatasetView({super.key, required this.dataset, required this.onDelete});

  final Dataset dataset;
  final VoidCallback onDelete;

  @override
  State<DatasetView> createState() => _DatasetViewState();
}

class _DatasetViewState extends State<DatasetView> {
  late final _rows = widget.dataset.preview();

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final d = widget.dataset;
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(SuSpace.s4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'First ${_rows.length} of ${d.rows} rows',
                  style: SuType.subtle(c),
                ),
              ),
              SuIconButton(
                icon: LucideIcons.trash2,
                semanticLabel: 'Delete dataset',
                onPressed: widget.onDelete,
              ),
            ],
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
