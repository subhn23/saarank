import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'importer.dart';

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

Future<void> _run<T>((SendPort, Future<T> Function(Progress)) args) async {
  final (port, work) = args;
  try {
    port.send((true, await work(port.send)));
  } on FormatException catch (e) {
    port.send((false, e.message as Object?));
  } catch (e) {
    port.send((false, '$e' as Object?));
  }
}

// These are top-level so their closures capture only what can cross isolates.
Future<BackgroundTask<Analysis>> analyzeInBackground(
  String path,
  Progress onProgress, {
  int sheet = 0,
}) => _start(_analyzeWork(path, sheet), onProgress, () {});

Future<Analysis> Function(Progress) _analyzeWork(String path, int sheet) =>
    (p) => analyzeFile(File(path), sheet: sheet, onProgress: p);

Future<BackgroundTask<bool>> importInBackground(
  String path,
  Analysis analysis,
  String dbPath,
  String name,
  Progress onProgress,
) => _start(_importWork(path, analysis, dbPath, name), onProgress, () {
  final temp = File('$dbPath.tmp');
  if (temp.existsSync()) temp.deleteSync();
});

Future<bool> Function(Progress) _importWork(
  String path,
  Analysis analysis,
  String dbPath,
  String name,
) => (p) async {
  await importTable(File(path), analysis, dbPath, name, onProgress: p);
  return true;
};
