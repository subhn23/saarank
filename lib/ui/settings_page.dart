import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../app/saarank_mark.dart';
import '../state/settings_cubit.dart';
import 'common.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final cubit = context.watch<SettingsCubit>();
    final settings = cubit.state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TopBar(title: 'Settings'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(SuSpace.s4),
            children: [
              Text('Theme', style: SuType.heading(c)),
              const SizedBox(height: SuSpace.s3),
              SuSegmented<String>(
                options: const {
                  'system': 'System',
                  'light': 'Light',
                  'dark': 'Dark',
                },
                value: settings.brightness?.name ?? 'system',
                onChanged: (v) => cubit.setBrightness(
                  Brightness.values.where((b) => b.name == v).firstOrNull,
                ),
              ),
              const SizedBox(height: SuSpace.s6),
              Text('Accent', style: SuType.heading(c)),
              const SizedBox(height: SuSpace.s3),
              SuAccentPicker(
                selected: settings.accent,
                onChanged: cubit.setAccent,
              ),
              const SizedBox(height: SuSpace.s6),
              Text('Chart summaries', style: SuType.heading(c)),
              const SizedBox(height: SuSpace.s3),
              SuSegmented<String>(
                options: const {'en': 'English', 'hi': 'हिन्दी'},
                value: settings.hindiSummaries ? 'hi' : 'en',
                onChanged: (v) => cubit.setHindiSummaries(v == 'hi'),
              ),
              const SizedBox(height: SuSpace.s6),
              Text('About', style: SuType.heading(c)),
              const SizedBox(height: SuSpace.s3),
              Row(
                children: [
                  SaarankMark(size: 40, color: c.accent),
                  const SizedBox(width: SuSpace.s4),
                  Expanded(
                    child: Text(
                      'Saarank (सारांक) 0.1.0\nApache-2.0 licence',
                      style: SuType.body(c),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: SuSpace.s3),
              Text(
                'Works fully offline: the app has no network permission.\n'
                'Fonts: IBM Plex (SIL Open Font License). Icons: Lucide (ISC).',
                style: SuType.subtle(c),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
