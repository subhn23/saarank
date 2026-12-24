import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/query/query.dart';
import 'package:saarank/interpret/interpreter.dart';
import 'package:saarank/interpret/lexicon.dart';
import 'package:saarank/state/ask_cubit.dart';

void main() {
  test(
    'a sure question is answered; an unsure one waits for the user',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/in.csv')
        ..writeAsStringSync('region,sales\nEast,100\nWest,50\nEast,25\n');
      final store = DatasetStore(dir);
      await importTable(file, await analyzeFile(file), store.newPath(), 'x');

      final cubit = AskCubit(
        store.list().single,
        load: (d) async => Interpreter(
          Lexicon.parse(File('assets/lang/words.json').readAsStringSync()),
          d.columns,
          textValues(d.path, d.columns),
        ),
        run: (path, spec, columns) async =>
            runChartFile(path, spec, columns, DateTime(2026, 12, 24)),
      );

      await cubit.ask('East ki bikri');
      expect(cubit.state.data!.rows.single.values.single, 125);

      await cubit.ask('sales by region except West');
      expect(cubit.state.data, isNull);
      expect(cubit.state.result!.unknown, ['except']);

      await cubit.show(cubit.state.result!.specs.single);
      expect(cubit.state.data, isNotNull);
      expect(cubit.suggestions.first, 'total sales by region');
      await cubit.close();
    },
  );
}
