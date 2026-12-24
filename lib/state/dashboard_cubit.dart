import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/chart_spec.dart';
import '../data/dataset_store.dart';
import '../data/query/query.dart';
import '../data/query/starter.dart';
import 'chart_cubit.dart';
import '../data/db.dart';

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
  const DashboardState([this.tiles, this.names = const [], this.current = 0]);

  /// The charts of the dashboard being shown; null while it is prepared.
  final List<Tile>? tiles;

  /// Every dashboard of this sheet.
  final List<String> names;
  final int current;

  @override
  List<Object?> get props => [tiles, names, current];
}

typedef StarterBuilder = Future<List<ChartSpec>> Function(Dataset dataset);

Future<List<ChartSpec>> _buildInBackground(Dataset dataset) {
  final path = dataset.path, columns = dataset.columns, table = dataset.table;
  return runIsolated(() => starterDashboardFile(path, columns, table: table));
}

/// The dashboards of one sheet. The first is made automatically.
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

  var _all = <Dashboard>[];
  var _current = 0;

  /// One loop fills the tiles; a second would calculate them twice.
  Future<void>? _filling;

  Future<void> _open() async {
    var saved = store.readDashboards(dataset);
    if (saved == null) {
      final specs = await _build(dataset);
      if (isClosed) return;
      saved = [Dashboard('Overview', specs)];
      store.writeDashboards(dataset, saved);
    }
    _all = saved;
    await _show(0);
  }

  void _emit(List<Tile> tiles) =>
      emit(DashboardState(tiles, [for (final d in _all) d.name], _current));

  Future<void> _show(int index) {
    _current = _all.isEmpty ? 0 : index.clamp(0, _all.length - 1);
    _emit([
      if (_all.isNotEmpty)
        for (final s in _all[_current].charts) Tile(s),
    ]);
    return _fill();
  }

  /// Calculates waiting tiles one at a time, so they appear as they are ready
  /// and a small phone is not asked to do everything at once.
  Future<void> _fill() =>
      _filling ??= _fillWaiting().whenComplete(() => _filling = null);

  Future<void> _fillWaiting() async {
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
      // The tile may have been edited, moved or removed meanwhile.
      _emit([for (final t in state.tiles!) identical(t, waiting) ? done : t]);
    }
  }

  /// Saves new charts for the dashboard being shown, keeping finished results.
  Future<void> _replace(List<Tile> tiles) async {
    final charts = [for (final t in tiles) t.spec];
    if (_all.isEmpty) {
      _all = [Dashboard('Overview', charts)];
      _current = 0;
    } else {
      _all = [..._all]..[_current] = Dashboard(_all[_current].name, charts);
    }
    store.writeDashboards(dataset, _all);
    _emit(tiles);
    await _fill();
  }

  /// Calculates every chart again, after the rows have changed.
  Future<void> recalculate() async {
    if (state.tiles == null) return;
    await _show(_current);
  }

  Future<void> select(int index) =>
      index == _current ? Future.value() : _show(index);

  /// Adds a dashboard and shows it.
  Future<void> create(String name, [List<ChartSpec> charts = const []]) {
    if (state.tiles == null) return Future.value();
    var unique = name;
    for (var n = 2; _all.any((d) => d.name == unique); n++) {
      unique = '$name ($n)';
    }
    _all = [..._all, Dashboard(unique, charts)];
    store.writeDashboards(dataset, _all);
    return _show(_all.length - 1);
  }

  Future<void> autoGenerate() async {
    final specs = await _build(dataset);
    if (!isClosed) await create('Overview', specs);
  }

  Future<void> deleteCurrent() {
    if (_all.isEmpty) return Future.value();
    _all = [..._all]..removeAt(_current);
    store.writeDashboards(dataset, _all);
    return _show(_current - 1);
  }

  Future<void> add(ChartSpec spec) => _replace([...state.tiles!, Tile(spec)]);

  Future<void> update(int index, ChartSpec spec) =>
      _replace([...state.tiles!]..[index] = Tile(spec));

  Future<void> remove(int index) =>
      _replace([...state.tiles!]..removeAt(index));

  /// Moves a chart [by] places; -1 is earlier.
  Future<void> move(int index, int by) {
    final to = index + by;
    if (to < 0 || to >= state.tiles!.length) return Future.value();
    final tiles = [...state.tiles!];
    tiles.insert(to, tiles.removeAt(index));
    return _replace(tiles);
  }
}
