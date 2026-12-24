import 'package:flutter/material.dart';

import '../data/dataset_store.dart';
import '../platform/files.dart';
import 'dataset_screen.dart';
import 'import_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.openStore});

  final Future<DatasetStore> Function() openStore;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  DatasetStore? _store;
  List<Dataset> _datasets = [];
  var _picking = false;

  @override
  void initState() {
    super.initState();
    widget.openStore().then((store) {
      _store = store;
      _refresh();
    });
  }

  void _refresh() {
    if (mounted) setState(() => _datasets = _store!.list());
  }

  Future<void> _import() async {
    setState(() => _picking = true);
    try {
      final file = await pickFile();
      if (file == null || !mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ImportScreen(
            store: _store!,
            path: file.path,
            fileName: file.name,
          ),
        ),
      );
      _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open that file.')),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _delete(Dataset dataset) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete dataset?'),
        content: Text(
          '"${dataset.name}" will be removed from this app. '
          'Your original file is not touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    _store!.delete(dataset);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saarank')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _store == null || _picking ? null : _import,
        icon: const Icon(Icons.upload_file),
        label: const Text('Import CSV'),
      ),
      body: _datasets.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bar_chart, size: 64),
                    SizedBox(height: 16),
                    Text("Your data's essence, offline."),
                    SizedBox(height: 8),
                    Text('Import a CSV file to begin.'),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                for (final d in _datasets)
                  ListTile(
                    leading: const Icon(Icons.table_chart),
                    title: Text(d.name),
                    subtitle: Text(
                      '${d.rows} rows, ${d.columns.length} columns',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete',
                      onPressed: () => _delete(d),
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => DatasetScreen(dataset: d),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
