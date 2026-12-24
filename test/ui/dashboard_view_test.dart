import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/core/chart_spec.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/query/query.dart';
import 'package:saarank/state/ask_cubit.dart';
import 'package:saarank/state/dashboard_cubit.dart';
import 'package:saarank/ui/dashboard_view.dart';
import 'package:sutra_ui/sutra_ui.dart';

class _Store extends DatasetStore {
  _Store() : super(Directory.systemTemp);

  @override
  List<Dashboard>? readDashboards(Dataset dataset) => const [
    Dashboard('Overview', [
      ChartSpec(kind: ChartKind.scorecard, measures: [Measure(Agg.count)]),
      ChartSpec(kind: ChartKind.scorecard, measures: [Measure(Agg.count)]),
    ]),
  ];

  @override
  void writeDashboards(Dataset dataset, List<Dashboard> dashboards) {}
}

void main() {
  testWidgets('charts and their menu fit on a narrow screen', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final data = Dataset('none.db', 'none', 2, []);
    final cubit = DashboardCubit(
      store: _Store(),
      dataset: data,
      run: (_, _) async => const ChartData([
        ChartRow('', [2]),
      ]),
    );
    await t.pumpWidget(
      SuApp(
        title: 'test',
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: cubit),
            BlocProvider(create: (_) => AskCubit(data)),
          ],
          child: const DashboardView(),
        ),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.bySemanticsLabel(RegExp('^Options for')).first);
    await t.pumpAndSettle();
    expect(find.text('Move later'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
