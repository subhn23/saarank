import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/dataset_store.dart';
import '../data/import/background.dart';
import '../data/import/importer.dart';
import '../data/profile/column_type.dart';

enum ImportStage { reading, review, importing, done, failed }

class ImportState extends Equatable {
  const ImportState({
    this.stage = ImportStage.reading,
    this.analysis,
    this.types = const [],
    this.sheets = const [],
    this.sheet = 0,
    this.rows = 0,
    this.error,
  });

  final ImportStage stage;
  final Analysis? analysis;

  /// The chosen type of each column.
  final List<ColumnType> types;
  final List<String> sheets;
  final int sheet;

  /// Rows handled so far.
  final int rows;
  final String? error;

  ImportState copyWith({
    ImportStage? stage,
    Analysis? analysis,
    List<ColumnType>? types,
    List<String>? sheets,
    int? rows,
    String? error,
  }) => ImportState(
    stage: stage ?? this.stage,
    analysis: analysis ?? this.analysis,
    types: types ?? this.types,
    sheets: sheets ?? this.sheets,
    sheet: sheet,
    rows: rows ?? this.rows,
    error: error ?? this.error,
  );

  @override
  List<Object?> get props => [
    stage,
    analysis,
    types,
    sheets,
    sheet,
    rows,
    error,
  ];
}

/// Reads a file, lets the user adjust it, then imports it. Closing the cubit
/// cancels whatever is running.
class ImportCubit extends Cubit<ImportState> {
  ImportCubit({required this.store, required this.path, required this.fileName})
    : super(const ImportState()) {
    _analyze();
  }

  final DatasetStore store;
  final String path;
  final String fileName;
  void Function()? _cancel;

  Future<void> selectSheet(int sheet) async {
    if (sheet == state.sheet || state.stage == ImportStage.importing) return;
    if (state.stage == ImportStage.reading) return;
    emit(ImportState(sheet: sheet, sheets: state.sheets));
    await _analyze();
  }

  void setType(int column, ColumnType type) {
    final types = [...state.types]..[column] = type;
    emit(state.copyWith(types: types));
  }

  Future<void> _analyze() => _run(() async {
    final task = await analyzeInBackground(path, _progress, sheet: state.sheet);
    final analysis = await _await(task);
    if (analysis == null) return;
    emit(
      state.copyWith(
        stage: ImportStage.review,
        analysis: analysis,
        types: [for (final c in analysis.columns) c.type],
        sheets: analysis.sheets,
      ),
    );
  });

  Future<void> import() async {
    final analysis = state.analysis;
    if (analysis == null || state.stage != ImportStage.review) return;
    for (var i = 0; i < analysis.columns.length; i++) {
      analysis.columns[i].type = state.types[i];
    }
    emit(state.copyWith(stage: ImportStage.importing, rows: 0));
    final sheet = state.sheets.length > 1
        ? ' – ${state.sheets[state.sheet]}'
        : '';
    await _run(() async {
      final task = await importInBackground(
        path,
        analysis,
        store.newPath(),
        '$fileName$sheet',
        _progress,
      );
      if (await _await(task) == true) {
        emit(state.copyWith(stage: ImportStage.done));
      }
    });
  }

  Future<T?> _await<T>(BackgroundTask<T> task) async {
    if (isClosed) {
      task.cancel();
      return null;
    }
    _cancel = task.cancel;
    final result = await task.result;
    _cancel = null;
    return isClosed ? null : result;
  }

  void _progress(int rows) {
    if (!isClosed) emit(state.copyWith(rows: rows));
  }

  Future<void> _run(Future<void> Function() work) async {
    try {
      await work();
    } catch (e) {
      if (!isClosed) {
        emit(state.copyWith(stage: ImportStage.failed, error: '$e'));
      }
    }
  }

  @override
  Future<void> close() {
    _cancel?.call();
    return super.close();
  }
}
