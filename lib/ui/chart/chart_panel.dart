import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../../core/chart_spec.dart';
import '../../state/chart_cubit.dart';
import '../pick_dialogs.dart';
import 'chart_labels.dart';
import 'chart_view.dart';
import 'summary_text.dart';

const _kinds = {
  ChartKind.bar: 'Bar',
  ChartKind.line: 'Line',
  ChartKind.pie: 'Pie',
  ChartKind.table: 'Table',
  ChartKind.scorecard: 'Scorecard',
};
const _grains = {
  TimeGrain.day: 'Day',
  TimeGrain.month: 'Month',
  TimeGrain.quarter: 'Quarter',
  TimeGrain.year: 'Year',
};
const _periods = {
  null: 'All time',
  Period.thisMonth: 'This month',
  Period.lastMonth: 'Last month',
  Period.thisYear: 'This year',
  Period.lastYear: 'Last year',
};

/// The chart and the choices that define it.
class ChartPanel extends StatelessWidget {
  const ChartPanel({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<ChartCubit, ChartState>(
    builder: (context, state) {
      final cubit = context.read<ChartCubit>();
      final spec = state.spec;
      final measure = spec.measures.first;
      final group = spec.dimension;
      final names = [for (final c in cubit.columns) c.$1];
      final period = spec.filters.whereType<PeriodFilter>().firstOrNull?.period;
      final chosen = cubit.filterChosen;
      final heading = measureLabel(measure);

      final choices = [
        SuDropdown<ChartKind>(
          label: 'Chart',
          options: _kinds,
          value: spec.kind,
          onChanged: cubit.setKind,
        ),
        // An empty string stands for "count rows".
        SuDropdown<String>(
          label: 'Value',
          options: {
            '': 'Count of rows',
            for (final n in cubit.numberColumns) n: n,
          },
          value: measure.column ?? '',
          onChanged: (v) => cubit.setValue(v.isEmpty ? null : v),
        ),
        if (measure.column != null)
          SuDropdown<Agg>(
            label: 'Summary',
            options: aggLabels,
            value: measure.agg,
            onChanged: cubit.setAgg,
          ),
        if (group != null)
          SuDropdown<String>(
            label: 'Group by',
            options: {for (final n in names) n: n},
            value: group.column,
            onChanged: cubit.setGroup,
          ),
        if (spec.kind == ChartKind.bar &&
            (measure.agg == Agg.sum || measure.agg == Agg.count))
          SuDropdown<String>(
            label: 'Split by',
            options: {
              '': 'Nothing',
              for (final (name, type) in cubit.columns)
                if (type.isLabel && name != group?.column) name: name,
            },
            value: spec.splitBy ?? '',
            onChanged: (v) => cubit.setSplit(v.isEmpty ? null : v),
          ),
        if (group?.grain != null)
          SuDropdown<TimeGrain>(
            label: 'Each',
            options: _grains,
            value: group!.grain,
            onChanged: cubit.setGrain,
          ),
        if (cubit.dateColumn != null)
          SuDropdown<Period?>(
            label: 'Period (${cubit.dateColumn})',
            options: _periods,
            value: period,
            hint: 'All time',
            onChanged: cubit.setPeriod,
          ),
        SuDropdown<String>(
          label: 'Filter on',
          options: {
            '': 'No filter',
            for (final (name, type) in cubit.columns)
              if (type.isLabel) name: name,
          },
          value: cubit.filterColumn ?? '',
          onChanged: (v) => cubit.setFilterColumn(v.isEmpty ? null : v),
        ),
        if (cubit.filterColumn != null)
          SuButton(
            label: chosen.isEmpty ? 'Choose values' : '${chosen.length} chosen',
            kind: SuButtonKind.tertiary,
            onPressed: () async {
              final all = [for (final v in state.filterValues) '$v'];
              final picked = await pickMany(
                context,
                title: cubit.filterColumn!,
                options: (find) async => [
                  for (final v in all)
                    if (v.toLowerCase().contains(find.trim().toLowerCase())) v,
                ],
                selected: chosen,
              );
              if (picked != null) await cubit.setFilterValues(picked);
            },
          ),
      ];

      final data = state.data;
      return ListView(
        padding: const EdgeInsets.all(SuSpace.s4),
        children: [
          if (state.error != null)
            SuNotification(status: SuStatus.warning, title: state.error!)
          else if (data == null)
            const SizedBox(height: 220, child: Center(child: SuSpinner()))
          else ...[
            ChartView(
              key: ValueKey(spec),
              spec: spec,
              data: data,
              headers: [group?.column ?? '', heading],
            ),
            SummaryText(spec: spec, data: data),
          ],
          const SizedBox(height: SuSpace.s5),
          LayoutBuilder(
            builder: (context, box) {
              // Two to a row on a phone.
              final columns = (box.maxWidth / 180).floor().clamp(1, 4);
              final width =
                  (box.maxWidth - SuSpace.s3 * (columns - 1)) / columns;
              return Wrap(
                spacing: SuSpace.s3,
                runSpacing: SuSpace.s3,
                children: [
                  for (final choice in choices)
                    SizedBox(width: width, child: choice),
                ],
              );
            },
          ),
        ],
      );
    },
  );
}
