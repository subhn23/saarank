/// 12,34,567.5: Indian digit grouping, at most two decimals.
String formatNumber(num? value) {
  if (value == null) return '–';
  var text = value is int ? '$value' : value.toStringAsFixed(2);
  if (text.contains('e')) return text;
  var fraction = '';
  final dot = text.indexOf('.');
  if (dot >= 0) {
    fraction = text.substring(dot).replaceFirst(RegExp(r'\.?0+$'), '');
    text = text.substring(0, dot);
  }
  final negative = text.startsWith('-');
  if (negative) text = text.substring(1);
  if (text.length > 3) {
    var head = text.substring(0, text.length - 3);
    final groups = [text.substring(text.length - 3)];
    while (head.length > 2) {
      groups.insert(0, head.substring(head.length - 2));
      head = head.substring(0, head.length - 2);
    }
    text = [head, ...groups].join(',');
  }
  return '${negative && (value != 0) ? '-' : ''}$text$fraction';
}

/// Short form for axes: 1.2K, 3.4L (lakh), 5Cr (crore).
String formatCompact(num value) {
  final a = value.abs();
  for (final (size, unit) in const [(1e7, 'Cr'), (1e5, 'L'), (1e3, 'K')]) {
    if (a >= size) {
      final short = (value / size).toStringAsFixed(1);
      return '${short.replaceFirst(RegExp(r'\.0$'), '')}$unit';
    }
  }
  return formatNumber(value);
}
