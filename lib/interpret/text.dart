/// Lower-cases, turns Devanagari digits into 0-9 and evens out spellings that
/// people type differently (nukta, chandrabindu).
String normalise(String text) => String.fromCharCodes([
  for (final c in text.toLowerCase().replaceAll('ँ', 'ं').codeUnits)
    if (c >= 0x966 && c <= 0x96F)
      c - 0x966 + 48
    else if (c >= 0x958 && c <= 0x95F)
      const [0x915, 0x916, 0x917, 0x91C, 0x921, 0x922, 0x92B, 0x92F][c - 0x958]
    else if (c != 0x93C) // nukta
      c,
]);

final _separator = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

/// Words of [text]; `sales_amt` is two words.
List<String> tokenise(String text) => [
  for (final t in normalise(text).split(_separator))
    if (t.isNotEmpty) t,
];

/// True if the words differ by one typed, missing or swapped letter. Only for
/// longer words, where that cannot easily turn one word into another.
bool nearlyEqual(String a, String b) {
  if (a.length < 5 || b.length < 5 || (a.length - b.length).abs() > 1) {
    return false;
  }
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  if (a.length == b.length) {
    if (i >= a.length - 1) return true;
    return a.substring(i + 1) == b.substring(i + 1) ||
        (a[i] == b[i + 1] &&
            a[i + 1] == b[i] &&
            a.substring(i + 2) == b.substring(i + 2));
  }
  final longer = a.length > b.length ? a : b;
  final shorter = a.length > b.length ? b : a;
  return longer.substring(i + 1) == shorter.substring(i);
}
