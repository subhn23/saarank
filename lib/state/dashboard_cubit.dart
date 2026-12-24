import 'dart:isolate';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/chart_spec.dart';
import '../data/dataset_store.dart';
import '../data/query/query.dart';
import '../data/query/starter.dart';
import 'chart_cubit.dart';

/// One chart on a dashboard. Both [data] and [error] are null while loading.
class Tile extends Equatable {
  const Tile(this.spec, {this.data, this.error});

  final ChartSpec spec;
  final ChartData? data;
  final String? error;

  @override
  List<Object?> get props => [spec, data, error];
}

class DashboardState extends Equatable {
  const DashboardState([this.tiles]);

  /// Null while the dashboard is being prepared.
  final List<Tile>? tiles;

  @override
  List<Object?> get props => [tiles];
}

typedef StarterBuilder = Future<List<ChartSpec>> Function(Dataset dataset);

Future<List<ChartSpec>> _buildInBackground(Dataset dataset) {
  final path = dataset.path, columns = dataset.columns, table = dataset.table;
  return Isolate.run(() => starterDashboardFile(path, columns, table: table));
}

/// The saved charts of a dataset, made automatically the first time.
class DashboardCubit extends Cubit<DashboardState> {
  DashboardCubit({
    required this.store,
    required this.dataset,
    this._run = runInBackground,
    this._build = _buildInBackground,
  }) : super(const DashboardState()) {
    ready = _open();
  }

  final DatasetStore store;
  final Dataset dataset;
  final ChartRunner _run;
  final StarterBuilder _build;

  /// Completes when the first results are in.
  late final Future<void> ready;

  List<ChartSpec> get _specs => [for (final t in state.tiles ?? []) t.spec];

  Future<void> _open() async {
    var specs = store.readDashboard(dataset);
    if (specs == null) {
      specs = await _build(dataset);
      if (isClosed) return;
      store.writeDashboard(dataset, specs);
    }
    emit(DashboardState([for (final s in specs) Tile(s)]));
    await _fill();
  }

  /// Calculates waiting tiles one at a time, so they appear as they are ready
  /// and a small phone is not asked to do everything at once.
  Future<void> _fill() async {
    while (!isClosed) {
      final waiting = state.tiles!
          .where((t) => t.data == null && t.error == null)
          .firstOrNull;
      if (waiting == null) return;
      Tile done;
      try {
        final data = await _run(dataset, waiting.spec);
        done = Tile(waiting.spec, data: data);
      } on FormatException catch (e) {
        done = Tile(waiting.spec, error: e.message);
      } catch (_) {
        done = Tile(waiting.spec, error: 'This chart could not be calculated.');
      }
      if (isClosed) return;
      // The tile may have been edited or removed meanwhile.
      emit(
        DashboardState([
          for (final t in state.tiles!) identical(t, waiting) ? done : t,
        ]),
      );
    }
  }

  Future<void> _replace(List<Tile> tiles) async {
    emit(DashboardState(tiles));
    store.writeDashboard(dataset, _specs);
    await _fill();
  }

  /// Calculates every chart again, after the rows have changed.
  Future<void> recalculate() async {
    if (state.tiles == null) return;
    emit(DashboardState([for (final s in _specs) Tile(s)]));
    await _fill();
  }

  Future<void> add(ChartSpec spec) => _replace([...state.tiles!, Tile(spec)]);

  Future<void> update(int index, ChartSpec spec) =>
      _replace([...state.tiles!]..[index] = Tile(spec));

  Future<void> remove(int index) =>
      _replace([...state.tiles!]..removeAt(index));
}
