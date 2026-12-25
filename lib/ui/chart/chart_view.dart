import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:sutra_ui/sutra_ui.dart';

import '../../core/chart_spec.dart';
import '../../data/query/query.dart';
import '../../core/format.dart';

// Categorical slots, validated for colour-blind separation on both of the
// app's backgrounds. In light mode some have low contrast, so the pie always
// lists its labels and values.
const _light = [0xFF257DE0, 0xFFF47230, 0xFF00B894, 0xFFF2A600, 0xFFEE7FAC];
const _dark = [0xFF338CED, 0xFFE76624, 0xFF00A888, 0xFFD28E05, 0xFFE24D8B];

/// The single number of a scorecard.
String scorecardText(ChartData data) =>
    formatNumber(data.rows.firstOrNull?.values.firstOrNull);

/// Draws the result of a chart. Flat and square-cornered, like the rest of the
/// app.
class ChartView extends StatelessWidget {
  const ChartView({
    super.key,
    required this.spec,
    required this.data,
    required this.headers,
    this.maxBars,
  });

  final ChartSpec spec;
  final ChartData data;

  /// Table headings: the group column, then each value.
  final List<String> headers;

  /// Fewer bars than the query returned, to keep a dashboard tile short.
  final int? maxBars;

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final empty =
        data.rows.isEmpty ||
        data.rows.every((r) => r.values.every((v) => v == null));
    if (empty) {
      return const SuEmptyState(
        kind: SuEmptyKind.noResults,
        title: 'No data to show',
        message: 'Try another filter or time period.',
      );
    }
    final shown = spec.kind == ChartKind.bar && maxBars != null
        ? math.min(maxBars!, data.rows.length)
        : data.rows.length;
    final note = data.groups > shown
        ? spec.kind == ChartKind.line
              ? 'Showing the last ${data.rows.length} of ${data.groups} points.'
              : 'Showing the top $shown of ${data.groups} groups.'
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        switch (spec.kind) {
          ChartKind.scorecard => _scorecard(c),
          ChartKind.bar when data.series.isNotEmpty => _SplitBars(
            data: data,
            rows: data.rows.take(shown).toList(),
            group: headers.first,
          ),
          ChartKind.bar => _Bars(rows: data.rows.take(shown).toList()),
          ChartKind.line => _Line(data: data),
          ChartKind.pie => _Pie(data: data, limited: spec.limit != null),
          ChartKind.table => _table(),
        },
        if (data.ignored > 0)
          Padding(
            padding: const EdgeInsets.only(top: SuSpace.s3),
            child: Text(
              '${formatNumber(data.ignored)} rows without a number are left out.',
              style: SuType.caption(c),
            ),
          ),
        if (note != null && spec.kind != ChartKind.pie)
          Padding(
            padding: const EdgeInsets.only(top: SuSpace.s3),
            child: Text(note, style: SuType.caption(c)),
          ),
      ],
    );
  }

  Widget _scorecard(SuColors c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(headers.last, style: SuType.subtle(c)),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          formatNumber(data.rows.first.values.first),
          style: SuType.display(c),
        ),
      ),
    ],
  );

  Widget _table() => SuDataTable(
    columns: headers,
    rows: [
      for (final r in data.rows)
        [r.label, for (final v in r.values) formatNumber(v)],
    ],
  );
}

/// Horizontal bars: long and Hindi labels stay readable on a phone.
class _Bars extends StatelessWidget {
  const _Bars({required this.rows});
  final List<ChartRow> rows;

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final values = [for (final r in rows) r.values.first ?? 0];
    final low = math.min<num>(0, values.reduce(math.min));
    final high = math.max<num>(0, values.reduce(math.max));
    final span = high == low ? 1 : high - low;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed)
          Semantics(
            label: '${row.label}: ${formatNumber(row.values.first)}',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: SuSpace.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SuType.subtle(c).copyWith(color: c.text),
                        ),
                      ),
                      const SizedBox(width: SuSpace.s3),
                      Text(
                        formatNumber(row.values.first),
                        style: SuType.subtle(c),
                      ),
                    ],
                  ),
                  const SizedBox(height: SuSpace.s1),
                  LayoutBuilder(
                    builder: (context, box) {
                      final zero = -low / span * box.maxWidth;
                      final length = values[i].abs() / span * box.maxWidth;
                      return SizedBox(
                        height: 12,
                        child: Stack(
                          children: [
                            Positioned(
                              left: values[i] < 0 ? zero - length : zero,
                              width: length,
                              top: 0,
                              bottom: 0,
                              child: ColoredBox(color: c.accent),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Bars made of one segment per series, with a legend. The same numbers can be
/// read as a table, so nothing depends on telling colours apart.
class _SplitBars extends StatefulWidget {
  const _SplitBars({
    required this.data,
    required this.rows,
    required this.group,
  });

  final ChartData data;
  final List<ChartRow> rows;
  final String group;

  @override
  State<_SplitBars> createState() => _SplitBarsState();
}

class _SplitBarsState extends State<_SplitBars> {
  var _numbers = false;

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final data = widget.data;
    final palette = c.background.computeLuminance() < 0.5 ? _dark : _light;
    final colours = [
      for (var i = 0; i < data.series.length; i++)
        data.otherSeries && i == data.series.length - 1
            ? c.borderStrong
            : Color(palette[i % palette.length]),
    ];
    // Negative parts cannot be stacked, so they are only listed.
    final negative = widget.rows.any((r) => r.parts.any((p) => p < 0));
    final numbers = _numbers || negative;
    var widest = 0.0;
    for (final r in widget.rows) {
      widest = math.max(widest, (r.values.first ?? 0).toDouble());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: SuSpace.s4,
          runSpacing: SuSpace.s2,
          children: [
            for (final (i, name) in data.series.indexed)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 12,
                    child: ColoredBox(color: colours[i]),
                  ),
                  const SizedBox(width: SuSpace.s2),
                  Text(name, style: SuType.caption(c)),
                ],
              ),
          ],
        ),
        const SizedBox(height: SuSpace.s3),
        if (numbers)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: (data.series.length + 2) * 112,
              child: SuDataTable(
                columns: [widget.group, ...data.series, 'Total'],
                rows: [
                  for (final r in widget.rows)
                    [
                      r.label,
                      for (final p in r.parts) formatNumber(p),
                      formatNumber(r.values.first),
                    ],
                ],
              ),
            ),
          )
        else
          for (final r in widget.rows)
            Semantics(
              label: [
                '${r.label}: ${formatNumber(r.values.first)}',
                for (final (i, p) in r.parts.indexed)
                  '${data.series[i]} ${formatNumber(p)}',
              ].join(', '),
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: SuSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SuType.subtle(c).copyWith(color: c.text),
                          ),
                        ),
                        Text(
                          formatNumber(r.values.first),
                          style: SuType.subtle(c),
                        ),
                      ],
                    ),
                    const SizedBox(height: SuSpace.s1),
                    LayoutBuilder(
                      builder: (context, box) => SizedBox(
                        height: 12,
                        child: Row(
                          children: [
                            for (final (i, p) in r.parts.indexed)
                              if (p > 0 && widest > 0)
                                Container(
                                  width: p / widest * box.maxWidth,
                                  // A gap keeps neighbours apart without
                                  // relying on colour.
                                  padding: const EdgeInsets.only(right: 2),
                                  child: ColoredBox(
                                    color: colours[i],
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        if (!negative)
          Align(
            alignment: Alignment.centerLeft,
            child: SuButton(
              label: numbers ? 'Show chart' : 'Show numbers',
              kind: SuButtonKind.tertiary,
              onPressed: () => setState(() => _numbers = !_numbers),
            ),
          ),
      ],
    );
  }
}

/// One line. Touch or drag to read a point.
class _Line extends StatefulWidget {
  const _Line({required this.data});
  final ChartData data;

  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final rows = widget.data.rows;
    final at = math.min(_picked ?? rows.length - 1, rows.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${rows[at].label}: ${formatNumber(rows[at].values.first)}',
          style: SuType.subtle(c).copyWith(color: c.text),
        ),
        const SizedBox(height: SuSpace.s2),
        LayoutBuilder(
          builder: (context, box) {
            void pick(Offset p) {
              final plot = box.maxWidth - _LinePainter.axis;
              final share = (p.dx - _LinePainter.axis) / plot;
              setState(
                () => _picked = (share * (rows.length - 1)).round().clamp(
                  0,
                  rows.length - 1,
                ),
              );
            }

            return GestureDetector(
              onTapDown: (d) => pick(d.localPosition),
              onHorizontalDragUpdate: (d) => pick(d.localPosition),
              child: CustomPaint(
                size: Size(box.maxWidth, 220),
                painter: _LinePainter(rows, at, c),
              ),
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.only(left: _LinePainter.axis),
          child: Row(
            children: [
              Expanded(child: _axisLabel(c, rows.first.label, TextAlign.left)),
              if (rows.length > 1) ...[
                const SizedBox(width: SuSpace.s3),
                Expanded(
                  child: _axisLabel(c, rows.last.label, TextAlign.right),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

Widget _axisLabel(SuColors c, String text, TextAlign align) => Text(
  text,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  textAlign: align,
  style: SuType.caption(c),
);

class _LinePainter extends CustomPainter {
  _LinePainter(this.rows, this.picked, this.colors);

  static const axis = 48.0;

  final List<ChartRow> rows;
  final int picked;
  final SuColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [for (final r in rows) r.values.first];
    final present = values.whereType<num>();
    final low = math.min<num>(0, present.reduce(math.min));
    final high = math.max<num>(0, present.reduce(math.max));
    final span = high == low ? 1 : high - low;
    const top = 8.0, bottom = 8.0;
    final height = size.height - top - bottom;
    double y(num v) => top + height * (1 - (v - low) / span);
    double x(int i) => rows.length == 1
        ? (axis + size.width) / 2
        : axis + (size.width - axis - 4) * i / (rows.length - 1);

    final grid = Paint()
      ..color = colors.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final v = low + span * i / 2;
      canvas.drawLine(Offset(axis, y(v)), Offset(size.width, y(v)), grid);
      final label = TextPainter(
        text: TextSpan(text: formatCompact(v), style: SuType.caption(colors)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: axis);
      label.paint(canvas, Offset(0, y(v) - label.height / 2));
      label.dispose();
    }

    final path = Path();
    var drawing = false;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) {
        drawing = false; // a gap, not a fall to zero
        continue;
      }
      drawing ? path.lineTo(x(i), y(v)) : path.moveTo(x(i), y(v));
      drawing = true;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (values.length == 1 || values[picked] != null) {
      canvas.drawLine(
        Offset(x(picked), top),
        Offset(x(picked), top + height),
        Paint()..color = colors.borderStrong,
      );
      final v = values[picked];
      if (v != null) {
        canvas.drawRect(
          Rect.fromCenter(center: Offset(x(picked), y(v)), width: 8, height: 8),
          Paint()..color = colors.accent,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.rows != rows || old.picked != picked || old.colors != colors;
}

/// A ring of the top groups, with everything else as "Other".
class _Pie extends StatelessWidget {
  const _Pie({required this.data, required this.limited});
  final ChartData data;

  /// Only the asked-for groups are wanted ("top 3").
  final bool limited;

  @override
  Widget build(BuildContext context) {
    final c = SuTheme.of(context);
    final dark = c.background.computeLuminance() < 0.5;
    final palette = dark ? _dark : _light;
    final rest = data.other;
    final slices = [
      for (final (i, r) in data.rows.indexed)
        (r.label, r.values.first ?? 0, Color(palette[i % palette.length])),
      if (rest != null && rest > 0) ('Other', rest, c.borderStrong),
    ];
    final total = slices.fold<num>(0, (a, s) => a + s.$2);
    // Shares of a whole make no sense with negative values or partial totals.
    if (slices.any((s) => s.$2 < 0) ||
        total <= 0 ||
        (!limited && data.groups > data.rows.length && rest == null)) {
      return const SuEmptyState(
        kind: SuEmptyKind.noResults,
        title: 'A pie chart cannot show this',
        message:
            'It needs positive sums or counts. Choose a bar chart instead.',
      );
    }
    return Column(
      children: [
        CustomPaint(
          size: const Size.square(200),
          painter: _PiePainter([for (final s in slices) (s.$2 / total, s.$3)]),
        ),
        const SizedBox(height: SuSpace.s4),
        for (final (label, value, colour) in slices)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: SuSpace.s1),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 12,
                  child: ColoredBox(color: colour),
                ),
                const SizedBox(width: SuSpace.s3),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SuType.subtle(c).copyWith(color: c.text),
                  ),
                ),
                Text(
                  '${formatNumber(value)} · ${(value / total * 100).toStringAsFixed(1)}%',
                  style: SuType.subtle(c),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PiePainter extends CustomPainter {
  _PiePainter(this.slices);
  final List<(double, Color)> slices;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(20);
    var start = -math.pi / 2;
    // A 2px gap keeps neighbouring slices apart without relying on colour.
    final gap = slices.length > 1 ? 2 / (ring.width / 2) : 0.0;
    for (final (share, colour) in slices) {
      final sweep = share * 2 * math.pi;
      canvas.drawArc(
        ring,
        start + gap / 2,
        math.max(sweep - gap, 0.005),
        false,
        Paint()
          ..color = colour
          ..style = PaintingStyle.stroke
          ..strokeWidth = 40,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_PiePainter old) => true;
}
