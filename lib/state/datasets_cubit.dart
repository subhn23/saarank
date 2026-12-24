import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/dataset_store.dart';

class DatasetsState extends Equatable {
  const DatasetsState({
    this.datasets = const [],
    this.query = '',
    this.openPath,
  });

  final List<Dataset> datasets;
  final String query;
  final String? openPath;

  Dataset? get open => datasets.where((d) => d.path == openPath).firstOrNull;

  List<Dataset> get shown => [
    for (final d in datasets)
      if (d.name.toLowerCase().contains(query.toLowerCase())) d,
  ];

  @override
  List<Object?> get props => [
    [for (final d in datasets) d.path],
    query,
    openPath,
  ];
}

class DatasetsCubit extends Cubit<DatasetsState> {
  DatasetsCubit(this.store) : super(DatasetsState(datasets: store.list()));

  final DatasetStore store;

  void _emit({
    String? query,
    String? Function()? openPath,
    bool reload = false,
  }) => emit(
    DatasetsState(
      datasets: reload ? store.list() : state.datasets,
      query: query ?? state.query,
      openPath: openPath == null ? state.openPath : openPath(),
    ),
  );

  void reload() => _emit(reload: true);
  void search(String query) => _emit(query: query);
  void openDataset(String path) => _emit(openPath: () => path);
  void closeDataset() => _emit(openPath: () => null);

  void delete(Dataset dataset) {
    store.delete(dataset);
    _emit(openPath: () => null, reload: true);
  }
}
