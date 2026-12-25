import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../core/chart_spec.dart';
import '../data/dataset_store.dart';
import '../export/render.dart';
import '../platform/files.dart';
import '../state/dashboard_cubit.dart';
import 'chart/chart_editor.dart';
import 'chart/chart_labels.dart';
import 'ask_panel.dart';
import 'chart/chart_view.dart';
import 'chart/summary_text.dart';
import 'pick_dialogs.dart';

/// Scorecards pair up; other charts take a full row on a phone and half on
/// wider screens.
class DashboardView extends StatefulWidget {
  const DashboardView({super.key});

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  /// What each tile draws, without its menu, for export.
  final _pictures = <int, GlobalKey>{};

  GlobalKey _picture(int index) => _pictures.putIfAbsent(index, GlobalKey.new);

  Future<void> _export(BuildContext context, {required bool pdf}) async {
    final state = context.read<DashboardCubit>().state;
    final background = SuTheme.of(context).background;
    final keys = [for (var i = 0; i < state.tiles!.length; i++) _picture(i)];
    // Characters no file system accepts.
    final name = state.names[state.current].replaceAll(
      RegExp(r'[\\/:*?"<>|]'),
      '-',
    );
    try {
      // Let the menu close before the tiles are copied.
      await WidgetsBinding.instance.endOfFrame;
      final bytes = pdf
          ? await exportPdf(keys)
          : await exportPng(keys, background);
      final saved = await saveFile(bytes, '$name.${pdf ? 'pdf' : 'png'}');
      if (saved && context.mounted) {
        showSuToast(context, 'Saved', status: SuStatus.success);
      }
    } catch (_) {
      if (context.mounted) {
        showSuToast(context, 'Could not export', status: SuStatus.error);
      }
    }
  }

  Future<void> _edit(BuildContext context, [int? index]) async {
    final cubit = context.read<DashboardCubit>();
    final spec = await Navigator.of(context).push(
      PageRouteBuilder<ChartSpec>(
        pageBuilder: (_, _, _) => ChartEditor(
          dataset: cubit.dataset,
          initial: index == null ? null : cubit.state.tiles![index].spec,
        ),
      ),
    );
    if (spec == null || cubit.isClosed) return;
    index == null ? await cubit.add(spec) : await cubit.update(index, spec);
  }

  Future<void> _create(BuildContext context) async {
    final cubit = context.read<DashboardCubit>();
    final name = await askName(context, 'New dashboard');
    if (name != null && !cubit.isClosed) await cubit.create(name);
  }

  /// Takes another dashboard's charts, not its data. Columns are matched by
  /// name.
  Future<void> _copy(BuildContext context) async {
    final cubit = context.read<DashboardCubit>();
    final store = cubit.store;
    final found = <(String, Dashboard)>[
      for (final file in store.list())
        for (final sheet in file.sheets)
          for (final d in store.readDashboards(sheet) ?? const <Dashboard>[])
            (
              [
                file.name,
                if (file.sheets.length > 1) sheet.sheet,
                d.name,
              ].join(' · '),
              d,
            ),
    ];
    final picked = await showSuDialog<Dashboard>(
      context,
      builder: (ctx) => SuDialog(
        title: 'Copy the layout of',
        actions: [
          SuButton(
            label: 'Cancel',
            kind: SuButtonKind.tertiary,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
        child: SizedBox(
          height: 320,
          child: ListView(
            children: [
              for (final (label, dashboard) in found)
                SuListTile(
                  title: label,
                  subtitle: '${dashboard.charts.length} charts',
                  onTap: () => Navigator.of(ctx).pop(dashboard),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && !cubit.isClosed) {
      await cubit.create(picked.name, picked.charts);
    }
  }

  Future<void> _deleteDashboard(BuildContext context) async {
    final cubit = context.read<DashboardCubit>();
    final name = cubit.state.names[cubit.state.current];
    final yes = await showSuDialog<bool>(
      context,
      builder: (ctx) => SuDialog(
        title: 'Delete dashboard?',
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
        child: Text('"$name" will be removed. The data is not touched.'),
      ),
    );
    if (yes == true && !cubit.isClosed) await cubit.deleteCurrent();
  }

  Widget _chooser(BuildContext context, DashboardState state) {
    final cubit = context.read<DashboardCubit>();
    final tiles = state.tiles ?? const <Tile>[];
    // Nothing still being calculated may go into a file.
    final ready =
        tiles.isNotEmpty &&
        tiles.every((t) => t.data != null || t.error != null);
    return Row(
      children: [
        Expanded(
          child: state.names.isEmpty
              ? Text('No dashboards', style: SuType.subtle(SuTheme.of(context)))
              : SuDropdown<int>(
                  options: state.names.asMap(),
                  value: state.current,
                  onChanged: cubit.select,
                ),
        ),
        const SizedBox(width: SuSpace.s2),
        SuMenu(
          items: [
            SuMenuItem(
              label: 'New dashboard',
              onPressed: () => _create(context),
            ),
            SuMenuItem(label: 'Auto-generate', onPressed: cubit.autoGenerate),
            SuMenuItem(
              label: 'Copy from another',
              onPressed: () => _copy(context),
            ),
            SuMenuItem(
              label: 'Export as PDF',
              onPressed: ready ? () => _export(context, pdf: true) : null,
            ),
            SuMenuItem(
              label: 'Export as PNG',
              onPressed: ready ? () => _export(context, pdf: false) : null,
            ),
            SuMenuItem(
              label: 'Delete dashboard',
              onPressed: state.names.isEmpty
                  ? null
                  : () => _deleteDashboard(context),
            ),
          ],
          anchorBuilder: (_, toggle, _) => SuIconButton(
            icon: LucideIcons.ellipsisVertical,
            semanticLabel: 'Dashboard options',
            onPressed: toggle,
          ),
        ),
      ],
    );
  }

  Future<void> _remove(BuildContext context, int index) async {
    final cubit = context.read<DashboardCubit>();
    final spec = cubit.state.tiles![index].spec;
    final yes = await showSuDialog<bool>(
      context,
      builder: (ctx) => SuDialog(
        title: 'Remove chart?',
        actions: [
          SuButton(
            label: 'Cancel',
            kind: SuButtonKind.secondary,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          SuButton(
            label: 'Remove',
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
        child: Text('"${chartTitle(spec)}" will be taken off the dashboard.'),
      ),
    );
    if (yes == true && !cubit.isClosed) await cubit.remove(index);
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<DashboardCubit, DashboardState>(
        builder: (context, state) {
          final tiles = state.tiles;
          if (tiles == null) {
            return const Center(child: SuSpinner(size: 40));
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(SuSpace.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AskPanel(),
                const SizedBox(height: SuSpace.s4),
                _chooser(context, state),
                const SizedBox(height: SuSpace.s3),
                LayoutBuilder(
                  builder: (context, box) {
                    const gap = SuSpace.s3;
                    final half = (box.maxWidth - gap) / 2;
                    final wide = box.maxWidth >= 720;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final (i, tile) in tiles.indexed)
                          SizedBox(
                            width: wide || tile.spec.kind == ChartKind.scorecard
                                ? half
                                : box.maxWidth,
                            child: _tile(context, i, tiles.length, tile),
                          ),
                      ],
                    );
                  },
                ),
                if (tiles.isEmpty)
                  const SuEmptyState(
                    icon: LucideIcons.chartColumn,
                    title: 'No charts yet',
                  ),
                const SizedBox(height: SuSpace.s4),
                SuButton(
                  label: 'Add chart',
                  icon: LucideIcons.plus,
                  kind: SuButtonKind.tertiary,
                  onPressed: () => _edit(context),
                ),
              ],
            ),
          );
        },
      );

  Widget _tile(BuildContext context, int index, int count, Tile tile) {
    final c = SuTheme.of(context);
    final spec = tile.spec;
    final data = tile.data;
    final title = chartTitle(spec);
    return Container(
      decoration: BoxDecoration(
        color: c.layer,
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RepaintBoundary(
            key: _picture(index),
            child: Container(
              color: c.layer,
              padding: const EdgeInsets.all(SuSpace.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: SuType.subtle(c).copyWith(color: c.text)),
                  const SizedBox(height: SuSpace.s2),
                  if (tile.error != null)
                    SuNotification(status: SuStatus.warning, title: tile.error!)
                  else if (data == null)
                    SizedBox(
                      height: spec.kind == ChartKind.scorecard ? 50 : 180,
                      child: const Center(child: SuSpinner()),
                    )
                  else if (spec.kind == ChartKind.scorecard)
                    // The tile's title already names the number.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(scorecardText(data), style: SuType.title(c)),
                    )
                  else
                    ChartView(
                      key: ValueKey(spec),
                      maxBars: 8,
                      spec: spec,
                      data: data,
                      headers: [
                        spec.dimension?.column ?? '',
                        measureLabel(spec.measures.first),
                      ],
                    ),
                  if (data != null && tile.error == null)
                    SummaryText(spec: spec, data: data),
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: SuMenu(
              items: [
                SuMenuItem(
                  label: 'Edit',
                  onPressed: () => _edit(context, index),
                ),
                SuMenuItem(
                  label: 'Move earlier',
                  onPressed: index == 0
                      ? null
                      : () => context.read<DashboardCubit>().move(index, -1),
                ),
                SuMenuItem(
                  label: 'Move later',
                  onPressed: index == count - 1
                      ? null
                      : () => context.read<DashboardCubit>().move(index, 1),
                ),
                SuMenuItem(
                  label: 'Remove',
                  onPressed: () => _remove(context, index),
                ),
              ],
              anchorBuilder: (_, toggle, _) => SuIconButton(
                icon: LucideIcons.ellipsis,
                semanticLabel: 'Options for $title',
                onPressed: toggle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
