import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

/// Appearance choices, kept in a small JSON file.
class AppSettings extends ChangeNotifier {
  AppSettings(this._file) {
    try {
      final json = jsonDecode(_file.readAsStringSync()) as Map;
      _brightness = Brightness.values
          .where((b) => b.name == json['brightness'])
          .firstOrNull;
      final accent = json['accent'] as int?;
      if (accent != null) {
        _accent = SuAccentChoice(
          id: json['accentId'] as String,
          seed: Color(accent),
        );
      }
    } on Exception {
      // No file yet, or unreadable: keep the defaults.
    }
  }

  final File _file;
  Brightness? _brightness;
  var _accent = SuAccentChoice.preset(SuAccents.cobalt);

  /// Null follows the system.
  Brightness? get brightness => _brightness;
  set brightness(Brightness? value) {
    _brightness = value;
    _save();
  }

  SuAccentChoice get accent => _accent;
  set accent(SuAccentChoice value) {
    _accent = value;
    _save();
  }

  void _save() {
    notifyListeners();
    _file.writeAsStringSync(
      jsonEncode({
        'brightness': _brightness?.name,
        'accentId': _accent.id,
        'accent': _accent.seed.toARGB32(),
      }),
    );
  }
}
