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
    this.sheets = const [],
    this.types = const [],
    this.keys = const [],
    this.sheet = 0,
    this.rows = 0,
    this.error,
  });

  final ImportStage stage;

  /// Every sheet with data.
  final List<Analysis> sheets;

  /// The chosen type of each column, and key column, of each sheet.
  final List<List<ColumnType>> types;
  final List<int?> keys;

  /// The sheet being reviewed.
  final int sheet;

  /// Rows handled so far.
  final int rows;
  final String? error;

  int get totalRows => sheets.fold(0, (n, a) => n + a.rows);

  ImportState copyWith({
    ImportStage? stage,
    List<Analysis>? sheets,
    List<List<ColumnType>>? types,
    List<int?>? keys,
    int? sheet,
    int? rows,
    String? error,
  }) => ImportState(
    stage: stage ?? this.stage,
    sheets: sheets ?? this.sheets,
    types: types ?? this.types,
    keys: keys ?? this.keys,
    sheet: sheet ?? this.sheet,
    rows: rows ?? this.rows,
    error: error ?? this.error,
  );

  @override
  List<Object?> get props => [stage, sheets, types, keys, sheet, rows, error];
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

  void selectSheet(int sheet) => emit(state.copyWith(sheet: sheet));

  void setType(int column, ColumnType type) {
    final types = [...state.types];
    types[state.sheet] = [...types[state.sheet]]..[column] = type;
    emit(state.copyWith(types: types));
  }

  void setKey(int? column) =>
      emit(state.copyWith(keys: [...state.keys]..[state.sheet] = column));

  Future<void> _analyze() => _run(() async {
    final task = await analyzeInBackground(path, _progress);
    final sheets = await _await(task);
    if (sheets == null) return;
    emit(
      state.copyWith(
        stage: ImportStage.review,
        sheets: sheets,
        types: [
          for (final a in sheets) [for (final c in a.columns) c.type],
        ],
        keys: [for (final a in sheets) a.key],
      ),
    );
  });

  Future<void> import() async {
    if (state.stage != ImportStage.review) return;
    final sheets = state.sheets;
    for (var s = 0; s < sheets.length; s++) {
      for (var i = 0; i < sheets[s].columns.length; i++) {
        sheets[s].columns[i].type = state.types[s][i];
      }
      sheets[s].key = state.keys[s];
    }
    emit(state.copyWith(stage: ImportStage.importing, rows: 0));
    await _run(() async {
      final task = await importInBackground(
        path,
        sheets,
        store.newPath(),
        fileName,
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
