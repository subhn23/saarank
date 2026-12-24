import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

/// Ticks over a list that can be narrowed by typing. Null if cancelled.
Future<List<String>?> pickMany(
  BuildContext context, {
  required String title,
  required Future<List<String>> Function(String find) options,
  required List<String> selected,
}) => showSuDialog<List<String>>(
  context,
  builder: (_) => _PickMany(title: title, options: options, selected: selected),
);

class _PickMany extends StatefulWidget {
  const _PickMany({
    required this.title,
    required this.options,
    required this.selected,
  });

  final String title;
  final Future<List<String>> Function(String find) options;
  final List<String> selected;

  @override
  State<_PickMany> createState() => _PickManyState();
}

class _PickManyState extends State<_PickMany> {
  late final _selected = {...widget.selected};
  final _find = TextEditingController();
  List<String> _shown = const [];
  var _latest = 0;

  @override
  void initState() {
    super.initState();
    _load('');
  }

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  Future<void> _load(String find) async {
    final request = ++_latest;
    final shown = await widget.options(find);
    if (mounted && request == _latest) setState(() => _shown = shown);
  }

  @override
  Widget build(BuildContext context) => SuDialog(
    title: widget.title,
    actions: [
      SuButton(
        label: 'Cancel',
        kind: SuButtonKind.tertiary,
        onPressed: () => Navigator.pop(context),
      ),
      SuButton(
        label: 'Clear',
        kind: SuButtonKind.tertiary,
        onPressed: () => Navigator.pop(context, <String>[]),
      ),
      SuButton(
        label: 'Apply',
        onPressed: () => Navigator.pop(context, _selected.toList()),
      ),
    ],
    child: SizedBox(
      height: 320,
      child: Column(
        children: [
          SuTextField(controller: _find, hint: 'Find', onChanged: _load),
          const SizedBox(height: SuSpace.s3),
          Expanded(
            child: ListView.builder(
              itemCount: _shown.length,
              itemBuilder: (context, i) {
                final value = _shown[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: SuSpace.s2),
                  child: SuCheckbox(
                    label: value.isEmpty ? '(blank)' : value,
                    value: _selected.contains(value),
                    onChanged: (on) => setState(
                      () => on ? _selected.add(value) : _selected.remove(value),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

/// Asks for a name. Null if cancelled or left blank.
Future<String?> askName(BuildContext context, String title) =>
    showSuDialog<String>(context, builder: (_) => _AskName(title: title));

class _AskName extends StatefulWidget {
  const _AskName({required this.title});
  final String title;

  @override
  State<_AskName> createState() => _AskNameState();
}

class _AskNameState extends State<_AskName> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => SuDialog(
    title: widget.title,
    actions: [
      SuButton(
        label: 'Cancel',
        kind: SuButtonKind.tertiary,
        onPressed: () => Navigator.pop(context),
      ),
      SuButton(label: 'Save', onPressed: _done),
    ],
    child: SuTextField(
      controller: _name,
      label: 'Name',
      autofocus: true,
      onSubmitted: (_) => _done(),
    ),
  );
}
