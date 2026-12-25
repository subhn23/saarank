// Runs the real app on a device or desktop, with its native database and
// isolates: flutter test integration_test -d macos
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/db.dart';
import 'package:saarank/export/render.dart';
import 'package:saarank/platform/key_store.dart';
import 'package:saarank/main.dart';
import 'package:saarank/platform/files.dart';
import 'package:saarank/ui/dashboard_view.dart';

// The system's key store asks for a password when a rebuilt app reads it, so
// only CI, where nobody has to answer, uses the real one.
const realKeys = bool.fromEnvironment('REAL_KEYS');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a dataset can be opened, asked about and searched', (t) async {
    expect(await filesDirectory(), isNotEmpty);

    final dir = Directory.systemTemp.createTempSync('saarank_test');
    final csv = File('${dir.path}/sales.csv')
      ..writeAsStringSync(
        [
          'date,region,city,sales',
          for (var i = 0; i < 300; i++)
            '2026-${(i % 12 + 1).toString().padLeft(2, '0')}-05,'
                '${['East', 'West', 'North'][i % 3]},City ${i % 7},${100 + i}',
        ].join('\n'),
      );
    final store = DatasetStore(Directory('${dir.path}/datasets')..createSync());
    await importTable(csv, await analyzeFile(csv), store.newPath(), 'sales');

    final screen = GlobalKey();
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shoot(String name) async {
      final boundary =
          screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('${Directory.systemTemp.path}/$name.png')
        ..writeAsBytesSync(png!.buffer.asUint8List());
      debugPrint('SHOT ${file.path}');
    }

    await t.pumpWidget(
      RepaintBoundary(
        key: screen,
        child: SaarankApp(
          directory: () async => dir,
          loadKey: realKeys
              ? loadDatabaseKey
              : ({required create}) async => 'ab' * 32,
        ),
      ),
    );
    await settle();
    // Saved unencrypted above, as an earlier version would have.
    final saved = Directory('${dir.path}/datasets')
        .listSync()
        .whereType<File>()
        .single;
    expect(isPlaintextDatabase(saved), isFalse);
    expect(
      databaseKey,
      realKeys ? await loadDatabaseKey(create: false) : 'ab' * 32,
    );
    await t.tap(find.text('sales'));
    await settle();
    expect(find.text('Total of sales'), findsWidgets);
    await shoot('dashboard');

    // Export with the real renderer; only the save dialog is left out.
    final tiles = [
      for (final w in t.widgetList(
        find.descendant(
          of: find.byType(DashboardView),
          matching: find.byType(RepaintBoundary),
        ),
      ))
        if (w.key case final GlobalKey key) key,
    ];
    expect(tiles, isNotEmpty);
    final exported = File('${Directory.systemTemp.path}/export.png')
      ..writeAsBytesSync(await exportPng(tiles, const Color(0xFFFFFFFF)));
    debugPrint('SHOT ${exported.path}');
    expect((await exportPdf(tiles)).length, greaterThan(1000));

    await t.enterText(find.byType(EditableText).last, 'East ki bikri');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await settle();
    expect(find.text('Add to dashboard'), findsOneWidget);

    await t.tap(find.text('Rows'));
    await settle();
    expect(find.textContaining('of 300'), findsOneWidget);
    await shoot('rows');

    // Edit the first row, and see it in the table and the dashboard.
    await t.tap(find.text('2026-01-05').first);
    await settle();
    await t.enterText(find.byType(EditableText).last, '10100');
    await t.tap(find.text('Save'));
    await settle();
    expect(find.text('10100'), findsOneWidget);
    await t.tap(find.text('Dashboard'));
    await settle();
    expect(find.text('84,850'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    dir.deleteSync(recursive: true);
  });
}
