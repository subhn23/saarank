import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../core/chart_spec.dart';
import '../state/ask_cubit.dart';
import '../state/dashboard_cubit.dart';
import 'chart/chart_editor.dart';
import 'chart/chart_labels.dart';
import 'chart/chart_view.dart';
import 'chart/summary_text.dart';

/// A question box and the answer to it.
class AskPanel extends StatefulWidget {
  const AskPanel({super.key});

  @override
  State<AskPanel> createState() => _AskPanelState();
}

class _AskPanelState extends State<AskPanel> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _ask([String? question]) {
    if (question != null) _text.text = question;
    FocusManager.instance.primaryFocus?.unfocus();
    context.read<AskCubit>().ask(_text.text);
  }

  void _clear() {
    _text.clear();
    context.read<AskCubit>().clear();
  }

  Future<void> _keep(ChartSpec spec, {required bool edit}) async {
    final dashboard = context.read<DashboardCubit>();
    var chosen = spec;
    if (edit) {
      final edited = await Navigator.of(context).push(
        PageRouteBuilder<ChartSpec>(
          pageBuilder: (_, _, _) => ChartEditor(
            dataset: dashboard.dataset,
            initial: spec,
            adding: true,
          ),
        ),
      );
      if (edited == null) return;
      chosen = edited;
    }
    if (dashboard.isClosed) return;
    await dashboard.add(chosen);
    if (!mounted) return;
    showSuToast(context, 'Added to the dashboard', status: SuStatus.success);
    _clear();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<AskCubit, AskState>(
    builder: (context, state) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SuTextField(
          controller: _text,
          label: 'Ask a question',
          hint: 'sales by region, पिछले महीने की बिक्री',
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _ask(),
          trailing: SuIconButton(
            icon: LucideIcons.search,
            semanticLabel: 'Ask',
            onPressed: _ask,
          ),
        ),
        if (state.question.isNotEmpty) ...[
          const SizedBox(height: SuSpace.s3),
          _answer(context, state),
        ],
      ],
    ),
  );

  Widget _answer(BuildContext context, AskState state) {
    final c = SuTheme.of(context);
    final cubit = context.read<AskCubit>();
    final spec = state.spec;
    final result = state.result;
    final data = state.data;
    final children = <Widget>[];
    if (state.busy) {
      children.add(
        const SizedBox(height: 80, child: Center(child: SuSpinner())),
      );
    } else if (state.error != null) {
      children.add(
        SuNotification(status: SuStatus.warning, title: state.error!),
      );
    } else if (spec != null && data != null) {
      children.addAll([
        // How the question was read, so a misreading is easy to spot.
        Text(chartTitle(spec), style: SuType.body(c)),
        const SizedBox(height: SuSpace.s3),
        if (spec.kind == ChartKind.scorecard)
          Text(scorecardText(data), style: SuType.title(c))
        else
          ChartView(
            key: ValueKey(spec),
            spec: spec,
            data: data,
            maxBars: 8,
            headers: [
              spec.dimension?.column ?? '',
              measureLabel(spec.measures.first),
            ],
          ),
        SummaryText(spec: spec, data: data),
        const SizedBox(height: SuSpace.s3),
        Wrap(
          spacing: SuSpace.s2,
          runSpacing: SuSpace.s2,
          children: [
            SuButton(
              label: 'Add to dashboard',
              icon: LucideIcons.plus,
              onPressed: () => _keep(spec, edit: false),
            ),
            SuButton(
              label: 'Change',
              icon: LucideIcons.pencil,
              kind: SuButtonKind.tertiary,
              onPressed: () => _keep(spec, edit: true),
            ),
          ],
        ),
      ]);
    } else if (result != null) {
      final why = [
        if (result.unknown.isNotEmpty)
          'I did not understand: ${result.unknown.join(', ')}.',
        ?result.problem,
      ].join(' ');
      children.addAll([
        SuNotification(
          status: SuStatus.warning,
          title: why.isEmpty ? 'Which did you mean?' : why,
        ),
        if (result.specs.isNotEmpty) ...[
          const SizedBox(height: SuSpace.s3),
          Text(
            why.isEmpty ? 'Choose one:' : 'Closest I can do:',
            style: SuType.subtle(c),
          ),
          for (final option in result.specs)
            SuListTile(
              title: chartTitle(option),
              onTap: () => cubit.show(option),
            ),
        ],
        const SizedBox(height: SuSpace.s3),
        Text('Try asking:', style: SuType.subtle(c)),
        for (final s in cubit.suggestions)
          SuListTile(title: s, onTap: () => _ask(s)),
      ]);
    }
    return Container(
      decoration: BoxDecoration(
        color: c.layer,
        border: Border.all(color: c.border),
      ),
      padding: const EdgeInsets.all(SuSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...children,
          Align(
            alignment: Alignment.centerRight,
            child: SuIconButton(
              icon: LucideIcons.x,
              semanticLabel: 'Clear answer',
              onPressed: _clear,
            ),
          ),
        ],
      ),
    );
  }
}
