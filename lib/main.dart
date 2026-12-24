import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import 'data/dataset_store.dart';
import 'platform/files.dart';
import 'state/datasets_cubit.dart';
import 'state/settings_cubit.dart';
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
  File? _settingsFile;

  @override
  void initState() {
    super.initState();
    widget.directory().then((dir) {
      if (!mounted) return;
      setState(() {
        _store = DatasetStore(Directory('${dir.path}/datasets'));
        _settingsFile = File('${dir.path}/settings.json');
      });
    });
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    // A mouse can drag wide tables, as a finger does.
    behavior: const ScrollBehavior().copyWith(
      dragDevices: PointerDeviceKind.values.toSet(),
    ),
    child: _app(),
  );

  Widget _app() {
    final file = _settingsFile;
    if (file == null) {
      return const SuApp(title: 'Saarank', home: SizedBox.expand());
    }
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => SettingsCubit(file)),
        BlocProvider(create: (_) => DatasetsCubit(_store!)),
      ],
      child: BlocBuilder<SettingsCubit, Settings>(
        builder: (context, settings) => SuApp(
          key: const ValueKey('saarank'),
          title: 'Saarank',
          brightness: settings.brightness,
          accent: settings.accent.seed,
          home: const HomeShell(),
        ),
      ),
    );
  }
}
