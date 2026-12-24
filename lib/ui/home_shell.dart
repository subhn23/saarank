import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../app/saarank_mark.dart';
import '../app/settings.dart';
import '../data/dataset_store.dart';
import 'common.dart';
import 'data_page.dart';
import 'settings_page.dart';

/// Bottom bar on phones, rail or sidebar on wider screens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store, required this.settings});

  final DatasetStore store;
  final AppSettings settings;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  var _tab = 0;

  static const _destinations = [
    SuDestination(label: 'Data', icon: LucideIcons.database),
    SuDestination(label: 'Settings', icon: LucideIcons.settings),
  ];

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    return HindiFallback(
      child: SuAdaptiveScaffold(
        destinations: _destinations,
        selectedIndex: _tab,
        onSelected: (i) => setState(() => _tab = i),
        sidebarHeader: Row(
          children: [
            SaarankMark(size: 26, color: c.accent),
            const SizedBox(width: SuSpace.s3),
            Text('Saarank', style: SuType.heading(c)),
          ],
        ),
        body: _tab == 0
            ? DataPage(store: widget.store)
            : SettingsPage(settings: widget.settings),
      ),
    );
  }
}
