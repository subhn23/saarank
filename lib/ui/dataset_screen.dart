import 'package:flutter/material.dart';

import '../data/dataset_store.dart';
import 'labels.dart';

/// The first rows of a dataset. Charts replace this in the next milestone.
class DatasetScreen extends StatefulWidget {
  const DatasetScreen({super.key, required this.dataset});

  final Dataset dataset;

  @override
  State<DatasetScreen> createState() => _DatasetScreenState();
}

class _DatasetScreenState extends State<DatasetScreen> {
  late final _rows = widget.dataset.preview();

  @override
  Widget build(BuildContext context) {
    final d = widget.dataset;
    return Scaffold(
      appBar: AppBar(title: Text(d.name)),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('First ${_rows.length} of ${d.rows} rows'),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  for (final (name, type) in d.columns)
                    DataColumn(label: Text('$name\n${typeLabel(type)}')),
                ],
                rows: [
                  for (final row in _rows)
                    DataRow(
                      cells: [
                        for (final v in row) DataCell(Text('${v ?? ''}')),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
