import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

/// Rows of text under headings; tapping a row opens it.
class RowTable extends StatelessWidget {
  const RowTable({
    super.key,
    required this.columns,
    required this.rows,
    required this.onTap,
  });

  final List<String> columns;
  final List<List<String>> rows;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    Widget line(List<String> cells, {bool header = false}) => Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: SuSpace.s4),
      decoration: BoxDecoration(
        color: header ? c.layerRaised : null,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          for (final cell in cells)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: SuSpace.s3),
                child: Text(
                  cell,
                  style: SuType.subtle(c).copyWith(
                    color: c.text,
                    fontWeight: header ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line(columns, header: true),
        for (final (i, row) in rows.indexed)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: line(row),
            ),
          ),
      ],
    );
  }
}
