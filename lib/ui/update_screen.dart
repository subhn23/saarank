import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../data/import/update.dart';
import '../state/update_cubit.dart';
import 'common.dart';

/// Progress, choices and result of an update from a newer file.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({
    super.key,
    required this.file,
    required this.fileName,
    required this.dbPath,
  });

  final String file;
  final String fileName;
  final String dbPath;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => UpdateCubit(file: file, dbPath: dbPath),
    child: HindiFallback(
      child: SafeArea(
        child: BlocBuilder<UpdateCubit, UpdateState>(
          // Leaving while the file is being written would hide the outcome.
          builder: (context, state) => PopScope(
            canPop: state.stage != UpdateStage.working,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TopBar(
                  title: 'Update from $fileName',
                  onBack: state.stage == UpdateStage.working
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
                Expanded(child: _body(context, state)),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _body(BuildContext context, UpdateState state) {
    final c = SuTheme.of(context);
    switch (state.stage) {
      case UpdateStage.working:
        return const Center(child: SuSpinner(size: 40));
      case UpdateStage.failed:
        return SuEmptyState(
          kind: SuEmptyKind.error,
          title: 'Not updated',
          message: state.error,
        );
      case UpdateStage.done:
        return Padding(
          padding: const EdgeInsets.all(SuSpace.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Updated', style: SuType.title(c)),
              const SizedBox(height: SuSpace.s4),
              Text('${state.summary}', style: SuType.body(c)),
              const SizedBox(height: SuSpace.s5),
              SuButton(
                label: 'Done',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        );
      case UpdateStage.choosing:
        return _choices(context, state);
    }
  }

  Widget _choices(BuildContext context, UpdateState state) {
    final c = SuTheme.of(context);
    final cubit = context.read<UpdateCubit>();
    final conflicts = state.summary!.conflicts;
    String show(Object? v) => v == null ? '(blank)' : '$v';
    Widget choice(Conflict k) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SuSpace.s4,
        vertical: SuSpace.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SuCheckbox(
            label: '${k.key} · ${k.column}',
            value: state.useFile.contains(k.id),
            onChanged: (on) => cubit.choose([k.id], useFile: on),
          ),
          Text(
            'Yours: ${show(k.mine)}   File: ${show(k.theirs)}',
            style: SuType.subtle(c),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(SuSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You edited these cells, and the file differs. Tick a cell to '
                'take the value from the file.',
                style: SuType.subtle(c),
              ),
              const SizedBox(height: SuSpace.s3),
              SuCheckbox(
                label: 'Take all from the file',
                value: state.useFile.length == conflicts.length,
                onChanged: (on) =>
                    cubit.choose(conflicts.map((k) => k.id), useFile: on),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: conflicts.length,
            itemBuilder: (_, i) => choice(conflicts[i]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(SuSpace.s4),
          child: SuButton(label: 'Update', onPressed: cubit.confirm),
        ),
      ],
    );
  }
}
