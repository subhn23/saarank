import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

/// Appearance choices.
class Settings extends Equatable {
  const Settings({
    this.brightness,
    this.accent = const SuAccentChoice(id: 'cobalt', seed: Color(0xFF0F62FE)),
    this.hindiSummaries = false,
  });

  /// The language of the sentences under a chart.
  final bool hindiSummaries;

  /// Null follows the system.
  final Brightness? brightness;
  final SuAccentChoice accent;

  @override
  List<Object?> get props => [brightness, accent, hindiSummaries];
}

/// Keeps [Settings] in a small JSON file.
class SettingsCubit extends Cubit<Settings> {
  SettingsCubit(this._file) : super(_read(_file));

  final File _file;

  static Settings _read(File file) {
    try {
      final json = jsonDecode(file.readAsStringSync()) as Map;
      return Settings(
        brightness: Brightness.values
            .where((b) => b.name == json['brightness'])
            .firstOrNull,
        accent: SuAccentChoice(
          id: json['accentId'] as String,
          seed: Color(json['accent'] as int),
        ),
        hindiSummaries: json['hindiSummaries'] == true,
      );
    } catch (_) {
      return const Settings(); // No file yet, or unreadable.
    }
  }

  void setBrightness(Brightness? value) => _save(
    Settings(
      brightness: value,
      accent: state.accent,
      hindiSummaries: state.hindiSummaries,
    ),
  );

  void setAccent(SuAccentChoice value) => _save(
    Settings(
      brightness: state.brightness,
      accent: value,
      hindiSummaries: state.hindiSummaries,
    ),
  );

  void setHindiSummaries(bool value) => _save(
    Settings(
      brightness: state.brightness,
      accent: state.accent,
      hindiSummaries: value,
    ),
  );

  void _save(Settings next) {
    emit(next);
    _file.writeAsStringSync(
      jsonEncode({
        'brightness': next.brightness?.name,
        'accentId': next.accent.id,
        'accent': next.accent.seed.toARGB32(),
        'hindiSummaries': next.hindiSummaries,
      }),
    );
  }
}
