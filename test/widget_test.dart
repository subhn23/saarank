import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/main.dart';

void main() {
  testWidgets('empty start screen offers an import', (tester) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.pumpWidget(
      SaarankApp(openStore: () async => DatasetStore(dir)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Import CSV'), findsOneWidget);
    expect(find.text('Import a CSV file to begin.'), findsOneWidget);
  });
}
