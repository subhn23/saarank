import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

/// Adds the Hindi face behind IBM Plex Sans.
class HindiFallback extends StatelessWidget {
  const HindiFallback({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Keep the system bar icons readable against the page.
    final dark = SuTheme.of(context).background.computeLuminance() < 0.5;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: const Color(0x00000000)),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamilyFallback: ['IBMPlexSansDevanagari']),
        child: child,
      ),
    );
  }
}

/// Title bar with a hairline under it.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.onBack});

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: EdgeInsets.fromLTRB(
        onBack == null ? SuSpace.s5 : SuSpace.s2,
        SuSpace.s1,
        SuSpace.s2,
        SuSpace.s1,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          if (onBack != null) ...[
            SuIconButton(
              icon: LucideIcons.arrowLeft,
              semanticLabel: 'Back',
              onPressed: onBack,
            ),
            const SizedBox(width: SuSpace.s2),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SuType.heading(c),
            ),
          ),
        ],
      ),
    );
  }
}
