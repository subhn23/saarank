import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/dataset_store.dart';
import '../data/edit.dart';
import 'common.dart';
import 'labels.dart';

/// Every value of one row, and what has happened to it. Pops true if saved.
class EditRowScreen extends StatefulWidget {
  const EditRowScreen({
    super.key,
    required this.dataset,
    required this.rowId,
    required this.values,
  });

  final Dataset dataset;
  final int rowId;
  final List<Object?> values;

  @override
  State<EditRowScreen> createState() => _EditRowScreenState();
}

class _EditRowScreenState extends State<EditRowScreen> {
  late final _text = [
    for (final v in widget.values) TextEditingController(text: '${v ?? ''}'),
  ];
  late final _history = rowHistory(widget.dataset, widget.rowId);
  var _errors = <int, String>{};

  @override
  void dispose() {
    for (final t in _text) {
      t.dispose();
    }
    super.dispose();
  }

  void _save() {
    final edits = <String, Object?>{};
    final errors = <int, String>{};
    for (var i = 0; i < _text.length; i++) {
      // Untouched fields keep their stored value and type.
      if (_text[i].text == '${widget.values[i] ?? ''}') continue;
      final (name, type) = widget.dataset.columns[i];
      try {
        edits[name] = parseInput(_text[i].text, type);
      } on FormatException catch (e) {
        errors[i] = e.message;
      }
    }
    if (errors.isNotEmpty) return setState(() => _errors = errors);
    try {
      editRow(widget.dataset, widget.rowId, edits);
      Navigator.of(context).pop(true);
    } catch (_) {
      showSuToast(context, 'Could not save.', status: SuStatus.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final columns = widget.dataset.columns;
    return HindiFallback(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TopBar(
              title: 'Edit row',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(SuSpace.s4),
                children: [
                  for (final (i, (name, type)) in columns.indexed) ...[
                    SuTextField(
                      controller: _text[i],
                      label: '$name (${typeLabel(type)})',
                      enabled: name != widget.dataset.key,
                      helper: name == widget.dataset.key
                          ? 'Key column: identifies the row, so it is fixed'
                          : null,
                      errorText: _errors[i],
                    ),
                    const SizedBox(height: SuSpace.s4),
                  ],
                  if (_history.isNotEmpty) ...[
                    Text('History', style: SuType.body(c)),
                    const SizedBox(height: SuSpace.s2),
                    for (final h in _history)
                      Padding(
                        padding: const EdgeInsets.only(bottom: SuSpace.s2),
                        child: Text(
                          '${h.at.toString().substring(0, 16)} · '
                          '${h.column == null ? 'Added from a file' : '${h.column}: ${h.before ?? '(blank)'} → ${h.after ?? '(blank)'}'}'
                          '${h.byEdit ? ' (edited here)' : ''}',
                          style: SuType.subtle(c),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(SuSpace.s4),
              child: SuButton(
                label: 'Save',
                icon: LucideIcons.check,
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
