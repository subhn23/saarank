import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'importer.dart';
import '../db.dart';

/// Work running on another isolate, so the screen stays responsive.
class BackgroundTask<T> {
  BackgroundTask._(this.result, this.cancel);

  /// Completes with null if the task is cancelled.
  final Future<T?> result;
  final void Function() cancel;
}

Future<BackgroundTask<T>> _start<T>(
  Future<T> Function(Progress onProgress) work,
  Progress onProgress,
  void Function() cleanUp,
) async {
  final port = ReceivePort();
  final done = Completer<T?>();
  final isolate = await Isolate.spawn(_run<T>, (
    port.sendPort,
    work,
    databaseKey,
  ), onExit: port.sendPort);
  var cancelled = false;
  port.listen((message) {
    if (message is int) {
      onProgress(message);
    } else if (message is (bool, Object?)) {
      if (done.isCompleted) return;
      final (ok, value) = message;
      ok ? done.complete(value as T) : done.completeError(value!);
    } else {
      // The isolate has exited.
      port.close();
      if (cancelled) cleanUp();
      if (done.isCompleted) return;
      cancelled
          ? done.complete(null)
          : done.completeError(StateError('The import stopped unexpectedly.'));
    }
  });
  return BackgroundTask._(done.future, () {
    cancelled = true;
    isolate.kill(priority: Isolate.immediate);
  });
}

Future<void> _run<T>(
  (SendPort, Future<T> Function(Progress), String?) args,
) async {
  final (port, work, key) = args;
  databaseKey = key;
  try {
    port.send((true, await work(port.send)));
  } on FormatException catch (e) {
    port.send((false, e.message as Object?));
  } catch (e) {
    port.send((false, '$e' as Object?));
  }
}

// These are top-level so their closures capture only what can cross isolates.
Future<BackgroundTask<List<Analysis>>> analyzeInBackground(
  String path,
  Progress onProgress,
) => _start(_analyzeWork(path), onProgress, () {});

Future<List<Analysis>> Function(Progress) _analyzeWork(String path) =>
    (p) => analyzeSheets(File(path), onProgress: p);

Future<BackgroundTask<bool>> importInBackground(
  String path,
  List<Analysis> sheets,
  String dbPath,
  String name,
  Progress onProgress,
) => _start(_importWork(path, sheets, dbPath, name), onProgress, () {
  final temp = File('$dbPath.tmp');
  if (temp.existsSync()) temp.deleteSync();
});

Future<bool> Function(Progress) _importWork(
  String path,
  List<Analysis> sheets,
  String dbPath,
  String name,
) => (p) async {
  await importTables(File(path), sheets, dbPath, name, onProgress: p);
  return true;
};
