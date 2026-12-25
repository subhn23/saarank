import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/query/query.dart';
import '../data/query/search.dart';
import '../state/rows_cubit.dart';
import '../core/format.dart';
import 'edit_row_screen.dart';
import 'labels.dart';
import 'pick_dialogs.dart';
import 'row_table.dart';
import '../data/db.dart';

/// Search, filters and pages over the rows of a dataset.
class RowsView extends StatefulWidget {
  const RowsView({super.key, required this.onChanged});

  /// A row was edited, so anything worked out from the rows is out of date.
  final VoidCallback onChanged;

  @override
  State<RowsView> createState() => _RowsViewState();
}

class _RowsViewState extends State<RowsView> {
  final _text = TextEditingController();
  Timer? _wait;

  RowsCubit get _cubit => context.read<RowsCubit>();

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  // Searching waits for a pause in typing.
  void _typed(String text) {
    _wait?.cancel();
    final cubit = _cubit;
    _wait = Timer(
      const Duration(milliseconds: 300),
      () => cubit.apply(cubit.state.query.copyWith(text: text)),
    );
  }

  /// This sheet's columns, then any linked sheet's.
  List<Field> _columnsFor(RowQuery query) => [
    ..._cubit.dataset.columns,
    ...?_cubit.dataset.linkTo(query.linked)?.columns,
  ];

  Future<void> _columns(RowQuery query) async {
    final names = [for (final (name, _) in _columnsFor(query)) name];
    final picked = await pickMany(
      context,
      title: 'Search in (none ticked: all)',
      options: (find) async => [
        for (final n in names)
          if (n.toLowerCase().contains(find.trim().toLowerCase())) n,
      ],
      selected: query.columns,
    );
    if (picked != null) {
      await _cubit.apply(_cubit.state.query.copyWith(columns: picked));
    }
  }

  Future<void> _filter(String column) async {
    final cubit = _cubit;
    final dataset = cubit.dataset;
    final path = dataset.path;
    var table = dataset.table;
    var index = dataset.columns.indexWhere((c) => c.$1 == column);
    if (index < 0) {
      // A column of the linked sheet is read from that sheet.
      final link = dataset.linkTo(cubit.state.query.linked);
      final at = link?.columns.indexWhere((c) => c.$1 == column) ?? -1;
      if (at < 0) return;
      (table, index) = (link!.table, link.stored[at]);
    }
    final picked = await pickMany(
      context,
      title: column,
      options: (find) =>
          runIsolated(() => filterChoicesFile(path, index, find, table: table)),
      selected: cubit.state.query.filters[column] ?? const [],
    );
    if (picked != null) await cubit.filter(column, picked);
  }

  Future<void> _save() async {
    final name = await askName(context, 'Save view');
    if (name != null && mounted) _cubit.saveView(name);
  }

  Future<void> _edit(RowPage page, int i) async {
    final cubit = _cubit;
    final saved = await Navigator.of(context).push<bool>(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => EditRowScreen(
          dataset: cubit.dataset,
          rowId: page.ids[i],
          // Linked values belong to the other sheet and are edited there.
          values: page.rows[i].sublist(0, cubit.dataset.columns.length),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    widget.onChanged();
    await cubit.refresh();
  }

  void _open(RowQuery view) {
    _wait?.cancel();
    _text.text = view.text;
    _cubit.apply(view);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<RowsCubit, RowsState>(
    builder: (context, state) {
      final c = SuTheme.of(context);
      final query = state.query;
      final page = state.page;
      final columns = _columnsFor(query);
      final linkable = _cubit.dataset.linkable;
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SuSpace.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SuTextField(
                  controller: _text,
                  hint: 'Search rows',
                  onChanged: _typed,
                  trailing: query.text.isEmpty
                      ? null
                      : SuIconButton(
                          icon: LucideIcons.x,
                          semanticLabel: 'Clear search',
                          onPressed: () {
                            _wait?.cancel();
                            _text.clear();
                            _cubit.apply(_cubit.state.query.copyWith(text: ''));
                          },
                        ),
                ),
                const SizedBox(height: SuSpace.s3),
                if (linkable.isNotEmpty) ...[
                  SuDropdown<String>(
                    label: 'Show fields from another sheet',
                    options: {
                      '': 'None',
                      for (final s in linkable) s.sheet: s.sheet,
                    },
                    value: query.linked ?? '',
                    onChanged: (name) =>
                        _cubit.linkSheet(name.isEmpty ? null : name),
                  ),
                  const SizedBox(height: SuSpace.s3),
                ],
                SuDropdown<String>(
                  options: {for (final (name, _) in columns) name: name},
                  value: null,
                  hint: 'Filter by a column',
                  onChanged: _filter,
                ),
                const SizedBox(height: SuSpace.s3),
                Wrap(
                  spacing: SuSpace.s2,
                  runSpacing: SuSpace.s2,
                  children: [
                    SuChip(
                      label: query.columns.isEmpty
                          ? 'All columns'
                          : '${query.columns.length} columns',
                      onPressed: () => _columns(query),
                    ),
                    for (final e in query.filters.entries)
                      SuChip(
                        label: '${e.key}: ${e.value.length}',
                        selected: true,
                        onPressed: () => _filter(e.key),
                        onDeleted: () => _cubit.filter(e.key, const []),
                      ),
                    if (!query.isEmpty)
                      SuChip(label: 'Save view', onPressed: _save),
                  ],
                ),
                if (state.views.isNotEmpty) ...[
                  const SizedBox(height: SuSpace.s3),
                  Text('Saved views', style: SuType.subtle(c)),
                  const SizedBox(height: SuSpace.s2),
                  Wrap(
                    spacing: SuSpace.s2,
                    runSpacing: SuSpace.s2,
                    children: [
                      for (final e in state.views.entries)
                        SuChip(
                          label: e.key,
                          selected: e.value == query,
                          onPressed: () => _open(e.value),
                          onDeleted: () => _cubit.deleteView(e.key),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: SuSpace.s4),
                if (state.failed)
                  const SuNotification(
                    status: SuStatus.warning,
                    title: 'The search could not be run.',
                  ),
                if (page != null) _pager(context, state, page),
              ],
            ),
          ),
          if (page == null && !state.failed)
            const Padding(
              padding: EdgeInsets.all(SuSpace.s6),
              child: Center(child: SuSpinner()),
            )
          else if (page != null && page.rows.isNotEmpty)
            SingleChildScrollView(
              key: ValueKey((query, state.offset)),
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: columns.length * 148,
                child: RowTable(
                  onTap: (i) => _edit(page, i),
                  columns: [
                    for (final (name, type) in columns)
                      '$name\n${typeLabel(type)}',
                  ],
                  rows: [
                    for (final row in page.rows)
                      [for (final v in row) '${v ?? ''}'],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _pager(BuildContext context, RowsState state, RowPage page) {
    final total = _cubit.dataset.rows;
    final end = state.offset + page.rows.length;
    final of = page.matched == total
        ? formatNumber(total)
        : '${formatNumber(page.matched)} (${formatNumber(total)} rows)';
    return Row(
      children: [
        Expanded(
          child: Text(
            state.busy
                ? 'Searching…'
                : page.matched == 0
                ? 'No rows match.'
                : '${formatNumber(state.offset + 1)}–${formatNumber(end)} of $of',
            style: SuType.subtle(SuTheme.of(context)),
          ),
        ),
        SuIconButton(
          icon: LucideIcons.chevronLeft,
          semanticLabel: 'Previous page',
          onPressed: state.offset == 0
              ? null
              : () => _cubit.showPage(state.offset - RowsCubit.pageSize),
        ),
        SuIconButton(
          icon: LucideIcons.chevronRight,
          semanticLabel: 'Next page',
          onPressed: end >= page.matched ? null : () => _cubit.showPage(end),
        ),
      ],
    );
  }
}
