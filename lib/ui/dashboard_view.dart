import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../core/chart_spec.dart';
import '../state/dashboard_cubit.dart';
import 'chart/chart_editor.dart';
import 'chart/chart_labels.dart';
import 'ask_panel.dart';
import 'chart/chart_view.dart';

/// Scorecards pair up; other charts take a full row on a phone and half on
/// wider screens.
class DashboardView extends StatelessWidget {
  const DashboardView({super.key});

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
                            child: _tile(context, i, tile),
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

  Widget _tile(BuildContext context, int index, Tile tile) {
    final c = SuTheme.of(context);
    final spec = tile.spec;
    final data = tile.data;
    final title = chartTitle(spec);
    return Container(
      decoration: BoxDecoration(
        color: c.layer,
        border: Border.all(color: c.border),
      ),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SuIconButton(
                icon: LucideIcons.pencil,
                semanticLabel: 'Edit $title',
                onPressed: () => _edit(context, index),
              ),
              SuIconButton(
                icon: LucideIcons.x,
                semanticLabel: 'Remove $title',
                onPressed: () => _remove(context, index),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
