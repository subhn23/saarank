import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

// Android has its own few lines of Kotlin (MainActivity): documents there are
// not ordinary files, so the chosen one is copied where the app can read it.
const _channel = MethodChannel('org.saarank.app/files');

/// Lets the user choose a file. Returns a path the app can read, or null.
Future<({String path, String name})?> pickFile() async {
  if (Platform.isAndroid) {
    final r = await _channel.invokeMapMethod<String, String>('pick');
    return r == null ? null : (path: r['path']!, name: r['name']!);
  }
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Spreadsheets',
        extensions: ['csv', 'tsv', 'txt', 'xlsx', 'xlsm', 'xls'],
      ),
    ],
  );
  return file == null ? null : (path: file.path, name: file.name);
}

/// Removes the copy [pickFile] made, so that no unencrypted copy of the data
/// is left behind. Elsewhere the path is the user's own file and is left alone.
void discardPicked(String path) {
  if (!Platform.isAndroid) return;
  final copy = File(path);
  if (copy.existsSync()) copy.deleteSync();
}

Future<String> filesDirectory() async => Platform.isAndroid
    ? (await _channel.invokeMethod<String>('filesDir'))!
    : (await getApplicationSupportDirectory()).path;
