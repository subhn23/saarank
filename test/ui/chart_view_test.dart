import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/core/chart_spec.dart';
import 'package:saarank/data/query/query.dart';
import 'package:saarank/ui/chart/chart_view.dart';
import 'package:sutra_ui/sutra_ui.dart';

void main() {
  const data = ChartData([
    ChartRow('पूर्व क्षेत्र with a very long name that will not fit', [
      1234567,
    ]),
    ChartRow('West', [-50]),
    ChartRow('North', [null]),
  ], groups: 3);

  for (final kind in ChartKind.values) {
    for (final brightness in Brightness.values) {
      testWidgets('${kind.name} draws on a small ${brightness.name} screen', (
        t,
      ) async {
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          SuApp(
            brightness: brightness,
            home: SingleChildScrollView(
              child: ChartView(
                spec: ChartSpec(kind: kind, measures: const [Measure(Agg.sum)]),
                data: data,
                headers: const ['region', 'Total'],
              ),
            ),
          ),
        );
        expect(t.takeException(), isNull);
      });
    }
  }
}
