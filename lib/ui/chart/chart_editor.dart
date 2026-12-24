import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../../core/chart_spec.dart';
import '../../data/dataset_store.dart';
import '../../state/chart_cubit.dart';
import '../common.dart';
import 'chart_panel.dart';

/// Full-screen chart builder. Pops with the chart to keep, or null.
class ChartEditor extends StatelessWidget {
  const ChartEditor({
    super.key,
    required this.dataset,
    this.initial,
    this.adding = false,
  });

  /// The chart is new, even if it starts from [initial].
  final bool adding;

  final Dataset dataset;
  final ChartSpec? initial;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => ChartCubit(dataset, initial: initial),
    child: HindiFallback(
      child: SafeArea(
        child: BlocBuilder<ChartCubit, ChartState>(
          builder: (context, state) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TopBar(
                title: initial == null || adding ? 'Add chart' : 'Edit chart',
                onBack: () => Navigator.of(context).pop(),
              ),
              const Expanded(child: ChartPanel()),
              Padding(
                padding: const EdgeInsets.all(SuSpace.s4),
                child: SuButton(
                  label: initial == null || adding
                      ? 'Add to dashboard'
                      : 'Save',
                  icon: LucideIcons.check,
                  onPressed: state.data == null
                      ? null
                      : () => Navigator.of(context).pop(state.spec),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
