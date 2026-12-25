import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../../core/chart_spec.dart';
import '../../data/query/query.dart';
import '../../state/settings_cubit.dart';
import '../../summary/summary.dart';

/// The sentences under a chart, in the language chosen in Settings.
class SummaryText extends StatelessWidget {
  const SummaryText({super.key, required this.spec, required this.data});

  final ChartSpec spec;
  final ChartData data;

  @override
  Widget build(BuildContext context) {
    // Absent where a screen is shown on its own, as in tests.
    final hindi =
        context.watch<SettingsCubit?>()?.state.hindiSummaries ?? false;
    final lines = summarise(spec, data, hindi: hindi);
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: SuSpace.s3),
      child: Text(lines.join('\n'), style: SuType.subtle(SuTheme.of(context))),
    );
  }
}
