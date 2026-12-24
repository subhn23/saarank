import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/main.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync());
  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('starts on an empty data page and keeps the theme', (t) async {
    await t.pumpWidget(SaarankApp(directory: () async => dir));
    await t.pumpAndSettle();
    expect(find.text('Import file'), findsOneWidget);
    expect(find.text('Import a CSV or Excel file to begin.'), findsOneWidget);

    await t.tap(find.text('Settings'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dark'));
    await t.pumpAndSettle();
    expect(
      File('${dir.path}/settings.json').readAsStringSync(),
      contains('"brightness":"dark"'),
    );
  });
}
