import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/import/update.dart';
import '../data/db.dart';

enum UpdateStage { working, choosing, done, failed }

class UpdateState extends Equatable {
  const UpdateState({
    this.stage = UpdateStage.working,
    this.summary,
    this.useFile = const {},
    this.error,
  });

  final UpdateStage stage;
  final UpdateSummary? summary;

  /// Conflicting cells to take from the file.
  final Set<String> useFile;
  final String? error;

  @override
  List<Object?> get props => [stage, summary, useFile, error];
}

typedef Updater = Future<UpdateSummary> Function(
  String file,
  String dbPath,
  Set<String> useFile,
  bool dryRun,
);

Future<UpdateSummary> _updateInBackground(
  String file,
  String dbPath,
  Set<String> useFile,
  bool dryRun,
) => runIsolated(
  () => updateDataset(File(file), dbPath, useFile: useFile, dryRun: dryRun),
);

/// Updates a dataset from a newer file, asking first about any cell edited in
/// the app that the file would overwrite.
class UpdateCubit extends Cubit<UpdateState> {
  UpdateCubit({
    required this.file,
    required this.dbPath,
    this._update = _updateInBackground,
  }) : super(const UpdateState()) {
    ready = _start();
  }

  final String file;
  final String dbPath;
  final Updater _update;
  late final Future<void> ready;

  Future<void> _start() => _guard(() async {
    final preview = await _update(file, dbPath, const {}, true);
    if (preview.conflicts.isEmpty) {
      await _apply(const {});
    } else if (!isClosed) {
      emit(UpdateState(stage: UpdateStage.choosing, summary: preview));
    }
  });

  void choose(Iterable<String> ids, {required bool useFile}) => emit(
    UpdateState(
      stage: state.stage,
      summary: state.summary,
      useFile: useFile
          ? {...state.useFile, ...ids}
          : state.useFile.difference(ids.toSet()),
    ),
  );

  Future<void> confirm() {
    if (state.stage != UpdateStage.choosing) return Future.value();
    final chosen = state.useFile;
    emit(const UpdateState());
    return _guard(() => _apply(chosen));
  }

  Future<void> _apply(Set<String> useFile) async {
    final summary = await _update(file, dbPath, useFile, false);
    if (!isClosed) {
      emit(UpdateState(stage: UpdateStage.done, summary: summary));
    }
  }

  Future<void> _guard(Future<void> Function() work) async {
    try {
      await work();
    } on FormatException catch (e) {
      if (!isClosed) {
        emit(UpdateState(stage: UpdateStage.failed, error: e.message));
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          const UpdateState(
            stage: UpdateStage.failed,
            error: 'The dataset could not be updated. Nothing was changed.',
          ),
        );
      }
    }
  }
}
