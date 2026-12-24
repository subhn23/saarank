import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/data/dataset_store.dart';
import 'package:saarank/data/edit.dart';
import 'package:saarank/data/import/importer.dart';
import 'package:saarank/data/import/update.dart';
import 'package:saarank/data/query/search.dart';
import 'package:saarank/state/update_cubit.dart';

void main() {
  late Directory dir;
  late DatasetStore store;

  File csv(String text) => File('${dir.path}/in.csv')..writeAsStringSync(text);

  Dataset data() => store.list().single;

  List<List<Object?>> rows() =>
      searchFile(data().path, data().columns, const RowQuery()).rows;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync();
    store = DatasetStore(Directory('${dir.path}/store')..createSync());
    final file = csv(
      'vehicle,fee,paid on\nXX01AB0001,100,2026-04-01\n'
      'XX02CD0002,200,2026-04-02\n',
    );
    await importTable(file, await analyzeFile(file), store.newPath(), 'x');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('an edit is checked, saved and remembered; the key is fixed', () {
    expect(data().key, 'vehicle');
    expect(
      () => parseInput('abc', data().columns[1].$2),
      throwsFormatException,
    );
    editRow(data(), 1, {'fee': 150});
    expect(rows().first[1], 150);
    final change = rowHistory(data(), 1).single;
    expect((change.column, change.before, change.after), ('fee', '100', '150'));
    expect(change.byEdit, isTrue);
    expect(() => editRow(data(), 1, {'vehicle': 'X'}), throwsArgumentError);
  });

  test('a newer file changes and adds, and keeps what it lacks', () async {
    final newer = csv(
      'vehicle,fee,paid on,note\n'
      'xx01ab 0001,120,2026-04-01,moved\n'
      'XX03EF0003,300,not yet,\n'
      'XX03EF0003,999,,\n',
    );
    final summary = await updateDataset(newer, data().path);
    expect(
      (summary.added, summary.changed, summary.notInFile, summary.skippedRows),
      (1, 2, 1, 1),
    );
    expect(summary.unfit, 1);
    expect(data().rows, 3);
    expect(data().columns.map((c) => c.$1), [
      'vehicle', 'fee', 'paid on', 'note', //
    ]);
    expect(rows(), [
      ['XX01AB0001', 120, '2026-04-01', 'moved'],
      ['XX02CD0002', 200, '2026-04-02', null],
      ['XX03EF0003', 300, null, null],
    ]);
    expect(rowHistory(data(), 3).single.column, isNull);
  });

  test('an edited cell is kept unless the file is chosen', () async {
    editRow(data(), 1, {'fee': 150});
    editRow(data(), 2, {'fee': 250});
    final newer = csv(
      'vehicle,fee,paid on\nXX01AB0001,111,2026-04-01\n'
      'XX02CD0002,222,2026-04-02\n',
    );
    final cubit = UpdateCubit(
      file: newer.path,
      dbPath: data().path,
      update: (file, db, useFile, dryRun) =>
          updateDataset(File(file), db, useFile: useFile, dryRun: dryRun),
    );
    await cubit.ready;
    expect(cubit.state.stage, UpdateStage.choosing);
    expect(cubit.state.summary!.conflicts.map((c) => (c.mine, c.theirs)), [
      (150, 111),
      (250, 222),
    ]);
    expect(rows().first[1], 150); // Nothing is written yet.
    cubit.choose([cubit.state.summary!.conflicts.first.id], useFile: true);
    await cubit.confirm();
    expect(cubit.state.stage, UpdateStage.done);
    expect([for (final r in rows()) r[1]], [111, 250]);
    await cubit.close();
  });

  test('without a key nothing is changed', () async {
    final other = DatasetStore(Directory('${dir.path}/o')..createSync());
    final file = csv('a,b\n1,x\n2,y\n');
    await importTable(file, await analyzeFile(file), other.newPath(), 'y');
    expect(
      updateDataset(file, other.list().single.path),
      throwsFormatException,
    );
  });
}
