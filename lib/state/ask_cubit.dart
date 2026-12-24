import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/chart_spec.dart';
import '../data/dataset_store.dart';
import '../data/profile/column_type.dart';
import '../data/query/query.dart';
import '../data/query/starter.dart';
import '../interpret/interpreter.dart';
import '../interpret/lexicon.dart';
import 'chart_cubit.dart';
import '../data/db.dart';

class AskState extends Equatable {
  const AskState({
    this.question = '',
    this.result,
    this.spec,
    this.data,
    this.error,
    this.busy = false,
  });

  final String question;
  final Interpretation? result;

  /// The chart being shown as the answer, once one is settled on.
  final ChartSpec? spec;
  final ChartData? data;
  final String? error;
  final bool busy;

  @override
  List<Object?> get props => [question, result, spec, data, error, busy];
}

Future<Interpreter> _loadInBackground(Dataset dataset) async {
  final lexicon = Lexicon.parse(
    await rootBundle.loadString('assets/lang/words.json'),
  );
  final path = dataset.path, columns = dataset.columns, table = dataset.table;
  final values = await runIsolated(
    () => textValues(path, columns, table: table),
  );
  return Interpreter(lexicon, columns, values);
}

/// Answers typed questions about one dataset.
class AskCubit extends Cubit<AskState> {
  AskCubit(
    this.dataset, {
    this._load = _loadInBackground,
    this._run = runInBackground,
  }) : super(const AskState());

  final Dataset dataset;
  final Future<Interpreter> Function(Dataset) _load;
  final ChartRunner _run;
  Future<Interpreter>? _interpreter;
  var _latest = 0;

  /// Questions that work for this dataset, offered when one is not understood.
  List<String> get suggestions {
    final value = measureColumns(dataset.columns).firstOrNull;
    final group = dataset.columns.where((c) => c.$2.isLabel).firstOrNull?.$1;
    final dated = dataset.columns.any((c) => c.$2 == ColumnType.date);
    if (value == null) {
      return [if (group != null) 'count by $group'];
    }
    return [
      if (group != null) 'total $value by $group',
      if (group != null) 'top 5 $group by $value',
      if (dated) 'monthly $value',
    ];
  }

  Future<void> ask(String question) async {
    if (question.trim().isEmpty) return clear();
    final request = ++_latest;
    emit(AskState(question: question, busy: true));
    try {
      final interpreter = await (_interpreter ??= _load(dataset));
      if (isClosed || request != _latest) return;
      final result = interpreter.interpret(question);
      if (result.isSure) {
        await show(result.specs.single, result: result);
      } else {
        // Never present a guess as the answer: the user picks or rephrases.
        emit(AskState(question: question, result: result));
      }
    } catch (_) {
      _interpreter = null;
      if (!isClosed && request == _latest) {
        emit(
          AskState(question: question, error: 'That could not be worked out.'),
        );
      }
    }
  }

  /// Draws [spec], either the sure answer or one the user chose.
  Future<void> show(ChartSpec spec, {Interpretation? result}) async {
    final request = ++_latest;
    final question = state.question;
    final kept = result ?? state.result;
    emit(AskState(question: question, result: kept, spec: spec, busy: true));
    ChartData? data;
    String? error = validateSpec(spec, dataset.columns);
    if (error == null) {
      try {
        data = await _run(dataset, spec);
      } catch (_) {
        error = 'The chart could not be calculated.';
      }
    }
    if (isClosed || request != _latest) return;
    emit(
      AskState(
        question: question,
        result: kept,
        spec: spec,
        data: data,
        error: error,
      ),
    );
  }

  /// The rows changed: drop the answer and the values read from them.
  void forget() {
    _interpreter = null;
    clear();
  }

  void clear() {
    _latest++;
    emit(const AskState());
  }
}
