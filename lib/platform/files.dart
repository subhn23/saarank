import 'package:flutter/services.dart';

const _channel = MethodChannel('org.saarank.app/files');

/// Lets the user choose a file. Returns a private copy of it, or null.
Future<({String path, String name})?> pickFile() async {
  final r = await _channel.invokeMapMethod<String, String>('pick');
  return r == null ? null : (path: r['path']!, name: r['name']!);
}

Future<String> filesDirectory() async =>
    (await _channel.invokeMethod<String>('filesDir'))!;
