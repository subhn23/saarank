enum ColumnType {
  integer,
  decimal,
  date,
  text,

  /// An identifier such as a vehicle number; spacing does not matter.
  code,
  boolean;

  /// Holds names or labels rather than numbers or dates.
  bool get isLabel => this == text || this == code || this == boolean;
}

enum ColumnRole { measure, dimension, time }

enum DateOrder { dayFirst, monthFirst }

const _nulls = {'', 'na', 'n/a', 'null', '-', '--'};

/// Returns null for blank and "not available" markers, else the trimmed value.
String? cleanValue(String raw) {
  final v = raw.trim();
  return _nulls.contains(v.toLowerCase()) ? null : v;
}

String _asciiDigits(String v) {
  if (!v.codeUnits.any((c) => c >= 0x966 && c <= 0x96F)) return v;
  return String.fromCharCodes(
    v.codeUnits.map((c) => c >= 0x966 && c <= 0x96F ? c - 0x966 + 48 : c),
  );
}

// Plain, Western (1,234,567) or Indian (12,34,567) digit grouping.
final _number = RegExp(
  r'^([+-])?(?:₹|Rs\.?)?\s*'
  r'(\d+|\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})'
  r'(\.\d+)?$',
);

num? _parseNumber(String value) {
  final m = _number.firstMatch(_asciiDigits(value));
  if (m == null) return null;
  final whole = m[2]!.replaceAll(',', '');
  // Leading zeros mean a code (PIN, item number). Very long digit runs are IDs.
  if (whole.length > 1 && whole.startsWith('0')) return null;
  if (whole.length > 15) return null;
  final text = '${m[1] ?? ''}$whole${m[3] ?? ''}';
  return m[3] == null ? int.parse(text) : double.parse(text);
}

int? parseInteger(String value) {
  final n = _parseNumber(value);
  return n is int ? n : null;
}

double? parseDecimal(String value) => _parseNumber(value)?.toDouble();

final _isoDate = RegExp(
  r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:[ T](\d{1,2}):(\d\d)(?::(\d\d))?)?',
);
final _shortDate = RegExp(
  r'^(\d{1,2})([-/. ])(\d{1,2}|[A-Za-z]{3,9})\2(\d{4}|\d\d)'
  r'(?: (\d{1,2}):(\d\d)(?::(\d\d))?)?$',
);
const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

/// Returns `yyyy-MM-dd` (with ` HH:mm:ss` if a time is given), or null.
String? parseDate(String value, DateOrder order) {
  final v = _asciiDigits(value);
  int year, month, day;
  final List<String?> time;
  final iso = _isoDate.firstMatch(v);
  if (iso != null) {
    // Reject trailing text other than a time zone or fraction of a second.
    final rest = v.substring(iso.end);
    if (!RegExp(r'^(\.\d+)?(Z|[+-]\d\d:?\d\d)?$').hasMatch(rest)) return null;
    year = int.parse(iso[1]!);
    month = int.parse(iso[2]!);
    day = int.parse(iso[3]!);
    time = [iso[4], iso[5], iso[6]];
  } else {
    final m = _shortDate.firstMatch(v);
    if (m == null) return null;
    final name = int.tryParse(m[3]!) == null;
    if (name) {
      final prefix = m[3]!.substring(0, 3).toLowerCase();
      day = int.parse(m[1]!);
      month = _months.indexOf(prefix) + 1;
    } else {
      final a = int.parse(m[1]!), b = int.parse(m[3]!);
      day = order == DateOrder.dayFirst ? a : b;
      month = order == DateOrder.dayFirst ? b : a;
    }
    year = int.parse(m[4]!);
    if (m[4]!.length == 2) year += year < 70 ? 2000 : 1900;
    time = [m[5], m[6], m[7]];
  }
  final check = DateTime.utc(year, month, day);
  if (month < 1 || check.month != month || check.day != day) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  final date = '${year.toString().padLeft(4, '0')}-${two(month)}-${two(day)}';
  if (time[0] == null) return date;
  final h = int.parse(time[0]!), min = int.parse(time[1]!);
  final s = int.parse(time[2] ?? '0');
  if (h > 23 || min > 59 || s > 59) return null;
  return '$date ${two(h)}:${two(min)}:${two(s)}';
}

const _truths = {
  'true': 'TRUE',
  'yes': 'TRUE',
  'false': 'FALSE',
  'no': 'FALSE',
};

final _codeText = RegExp(r'^[A-Z0-9 /_-]{2,30}$');
final _codeLetter = RegExp('[A-Z]');
final _codeDigit = RegExp(r'[0-9]');
final _runs = RegExp(r'\s+');

/// Capitals and digits together, as in a registration or part number.
bool looksLikeCode(String v) =>
    _codeText.hasMatch(v) && _codeLetter.hasMatch(v) && _codeDigit.hasMatch(v);

/// The form of a key value that rows are matched by.
String normaliseKey(Object? value, ColumnType type) {
  if (value == null) return '';
  final text = '$value'.trim().toUpperCase();
  return text.replaceAll(_runs, type == ColumnType.code ? '' : ' ');
}

/// Converts a raw cell to what is stored for [type]; null if it does not fit.
Object? convertValue(String raw, ColumnType type, DateOrder order) {
  final v = cleanValue(raw);
  if (v == null) return null;
  return switch (type) {
    ColumnType.integer => parseInteger(v),
    ColumnType.decimal => parseDecimal(v),
    ColumnType.date => parseDate(v, order),
    ColumnType.text || ColumnType.code => v,
    ColumnType.boolean => _truths[v.toLowerCase()],
  };
}

/// Watches every value of one column and decides its type.
class ColumnProfiler {
  static const _giveUp = 1000;

  var values = 0;
  var _notBoolean = 0, _notCode = 0;

  /// Null once a value has repeated.
  Set<String>? _seen = {};
  var _notInteger = 0, _notDecimal = 0, _notDayFirst = 0, _notMonthFirst = 0;
  final samples = <String>[];

  void add(String raw) {
    final v = cleanValue(raw);
    if (v == null) return;
    values++;
    if (_truths[v.toLowerCase()] == null) _notBoolean++;
    if (!looksLikeCode(v)) _notCode++;
    if (_seen != null && !_seen!.add(normaliseKey(v, ColumnType.text))) {
      _seen = null;
    }
    if (samples.length < 3 && !samples.contains(v)) samples.add(v);
    final number = _parseNumber(v);
    if (number is! int) _notInteger++;
    if (number == null) _notDecimal++;
    // A column that has already failed to be a date in both orders many times
    // is text or numbers: stop paying for the date patterns.
    if (_notDayFirst > _giveUp && _notMonthFirst > _giveUp) {
      _notDayFirst++;
      _notMonthFirst++;
      return;
    }
    if (parseDate(v, DateOrder.dayFirst) == null) _notDayFirst++;
    if (parseDate(v, DateOrder.monthFirst) == null) _notMonthFirst++;
  }

  /// Day-first unless the data only makes sense month-first.
  DateOrder get dateOrder =>
      _notMonthFirst < _notDayFirst ? DateOrder.monthFirst : DateOrder.dayFirst;

  /// How many values would be left blank if the column had [type].
  int misfits(ColumnType type) => switch (type) {
    ColumnType.integer => _notInteger,
    ColumnType.decimal => _notDecimal,
    ColumnType.date =>
      dateOrder == DateOrder.dayFirst ? _notDayFirst : _notMonthFirst,
    ColumnType.text || ColumnType.code => 0,
    ColumnType.boolean => _notBoolean,
  };

  /// Whether every one of [rows] rows has its own value, as a key must.
  bool unique(int rows) => _seen != null && values == rows;

  ColumnType get type {
    if (values == 0) return ColumnType.text;
    for (final t in [
      ColumnType.boolean,
      ColumnType.integer,
      ColumnType.decimal,
      ColumnType.date,
    ]) {
      if (misfits(t) == 0) return t;
    }
    return _notCode == 0 ? ColumnType.code : ColumnType.text;
  }
}

final _labelName = RegExp(
  r'(^|[_ .-])(id|no|code|pin|pincode|phone|mobile|year|month)($|[_ .-])',
  caseSensitive: false,
);

/// Numbers that only label things (IDs, years) are dimensions, not measures.
ColumnRole roleFor(String name, ColumnType type) {
  if (type == ColumnType.date) return ColumnRole.time;
  if (type.isLabel || _labelName.hasMatch(name)) {
    return ColumnRole.dimension;
  }
  return ColumnRole.measure;
}
