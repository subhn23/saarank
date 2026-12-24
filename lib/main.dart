import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

import 'app/settings.dart';
import 'data/dataset_store.dart';
import 'platform/files.dart';
import 'ui/home_shell.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'IBM Plex Sans Devanagari',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  runApp(const SaarankApp());
}

Future<Directory> _appDirectory() async => Directory(await filesDirectory());

class SaarankApp extends StatefulWidget {
  const SaarankApp({super.key, this.directory = _appDirectory});

  /// Where datasets and settings are kept.
  final Future<Directory> Function() directory;

  @override
  State<SaarankApp> createState() => _SaarankAppState();
}

class _SaarankAppState extends State<SaarankApp> {
  DatasetStore? _store;
  AppSettings? _settings;

  @override
  void initState() {
    super.initState();
    widget.directory().then((dir) {
      if (!mounted) return;
      setState(() {
        _store = DatasetStore(Directory('${dir.path}/datasets'));
        _settings = AppSettings(File('${dir.path}/settings.json'));
      });
    });
  }

  @override
  void dispose() {
    _settings?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    if (settings == null) {
      return const SuApp(title: 'Saarank', home: SizedBox.expand());
    }
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => SuApp(
        key: const ValueKey('saarank'),
        title: 'Saarank',
        brightness: settings.brightness,
        accent: settings.accent.seed,
        home: HomeShell(store: _store!, settings: settings),
      ),
    );
  }
}
