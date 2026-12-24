import 'dart:io';

import 'package:flutter/material.dart';

import 'data/dataset_store.dart';
import 'platform/files.dart';
import 'ui/home_screen.dart';

void main() => runApp(const SaarankApp());

Future<DatasetStore> _defaultStore() async =>
    DatasetStore(Directory('${await filesDirectory()}/datasets'));

class SaarankApp extends StatelessWidget {
  const SaarankApp({super.key, this.openStore = _defaultStore});

  final Future<DatasetStore> Function() openStore;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Saarank',
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
      ),
      home: HomeScreen(openStore: openStore),
    );
  }
}
