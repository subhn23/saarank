import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/dataset_store.dart';
import '../data/query/search.dart';
import '../data/db.dart';

class RowsState extends Equatable {
  const RowsState({
    this.query = const RowQuery(),
    this.page,
    this.offset = 0,
    this.views = const {},
    this.failed = false,
    this.busy = false,
  });

  final RowQuery query;

  /// Null until the first search finishes.
  final RowPage? page;
  final int offset;
  final Map<String, RowQuery> views;
  final bool failed;

  /// A search is running; [page] still holds the previous one.
  final bool busy;

  RowsState copyWith({
    RowQuery? query,
    RowPage? page,
    int? offset,
    Map<String, RowQuery>? views,
    bool failed = false,
    bool? busy,
  }) => RowsState(
    query: query ?? this.query,
    page: page ?? this.page,
    offset: offset ?? this.offset,
    views: views ?? this.views,
    failed: failed,
    busy: busy ?? this.busy,
  );

  @override
  List<Object?> get props => [query, page, offset, views, failed, busy];
}

typedef RowSearcher = Future<RowPage> Function(
  Dataset dataset,
  RowQuery query,
  int offset,
);

Future<RowPage> _searchInBackground(
  Dataset dataset,
  RowQuery query,
  int offset,
) {
  final path = dataset.path, columns = dataset.columns, table = dataset.table;
  final link = dataset.linkTo(query.linked);
  return runIsolated(
    () => searchFile(
      path,
      columns,
      query,
      offset: offset,
      table: table,
      link: link,
    ),
  );
}

/// Searching and filtering the rows of one dataset.
class RowsCubit extends Cubit<RowsState> {
  RowsCubit({
    required this.store,
    required this.dataset,
    this._search = _searchInBackground,
  }) : super(RowsState(views: store.readViews(dataset))) {
    ready = _show(state.query, 0);
  }

  static const pageSize = 50;

  final DatasetStore store;
  final Dataset dataset;
  final RowSearcher _search;

  /// Completes when the first page is in.
  late final Future<void> ready;
  var _latest = 0;

  Future<void> _show(RowQuery query, int offset) async {
    final request = ++_latest;
    emit(state.copyWith(query: query, busy: true));
    try {
      final page = await _search(dataset, query, offset);
      if (isClosed || request != _latest) return;
      emit(state.copyWith(page: page, offset: offset, busy: false));
    } catch (_) {
      if (!isClosed && request == _latest) {
        emit(state.copyWith(failed: true, busy: false));
      }
    }
  }

  Future<void> apply(RowQuery query) =>
      query == state.query ? Future.value() : _show(query, 0);

  /// Shows another sheet's columns beside these, or none. Choices made about
  /// the previous linked sheet's columns no longer apply.
  Future<void> linkSheet(String? name) =>
      apply(RowQuery(text: state.query.text, linked: name));

  Future<void> showPage(int offset) => _show(state.query, offset);

  /// Reads the current page again, after a row has changed.
  Future<void> refresh() => _show(state.query, state.offset);

  Future<void> filter(String column, List<String> values) {
    final filters = {...state.query.filters};
    values.isEmpty ? filters.remove(column) : filters[column] = values;
    return apply(state.query.copyWith(filters: filters));
  }

  void saveView(String name) {
    final views = {...state.views, name: state.query};
    store.writeViews(dataset, views);
    emit(state.copyWith(views: views));
  }

  void deleteView(String name) {
    final views = {...state.views}..remove(name);
    store.writeViews(dataset, views);
    emit(state.copyWith(views: views));
  }
}
