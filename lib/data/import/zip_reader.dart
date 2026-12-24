import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Largest total unpacked size accepted, as a guard against zip bombs.
const maxUnpackedBytes = 600 * 1024 * 1024;

const _damaged = FormatException('This Excel file is damaged or unsupported.');

class _Entry {
  const _Entry(this.method, this.packed, this.offset);
  final int method, packed, offset;
}

/// Just enough of the zip format to stream the parts of an .xlsx file
/// without holding them in memory.
class ZipReader {
  ZipReader._(this._file, this._entries);

  final File _file;
  final Map<String, _Entry> _entries;

  static Future<ZipReader> open(File file) async {
    final raf = await file.open();
    try {
      final length = await raf.length();
      final tailSize = length < 65557 ? length : 65557;
      await raf.setPosition(length - tailSize);
      final tail = await raf.read(tailSize);
      final t = ByteData.sublistView(tail);
      var end = tail.length - 22;
      while (end >= 0 && t.getUint32(end, Endian.little) != 0x06054b50) {
        end--;
      }
      if (end < 0) throw _damaged;
      final count = t.getUint16(end + 10, Endian.little);
      final size = t.getUint32(end + 12, Endian.little);
      final start = t.getUint32(end + 16, Endian.little);
      if (start == 0xFFFFFFFF || start + size > length) throw _damaged;

      await raf.setPosition(start);
      final dir = await raf.read(size);
      final d = ByteData.sublistView(dir);
      final entries = <String, _Entry>{};
      var at = 0, unpacked = 0;
      for (var i = 0; i < count; i++) {
        if (at + 46 > dir.length ||
            d.getUint32(at, Endian.little) != 0x02014b50) {
          throw _damaged;
        }
        final nameLength = d.getUint16(at + 28, Endian.little);
        final name = utf8.decode(
          dir.sublist(at + 46, at + 46 + nameLength),
          allowMalformed: true,
        );
        unpacked += d.getUint32(at + 24, Endian.little);
        entries[name] = _Entry(
          d.getUint16(at + 10, Endian.little),
          d.getUint32(at + 20, Endian.little),
          d.getUint32(at + 42, Endian.little),
        );
        at +=
            46 +
            nameLength +
            d.getUint16(at + 30, Endian.little) +
            d.getUint16(at + 32, Endian.little);
      }
      if (unpacked > maxUnpackedBytes) {
        throw const FormatException('This Excel file is too large.');
      }
      return ZipReader._(file, entries);
    } finally {
      await raf.close();
    }
  }

  bool has(String name) => _entries.containsKey(name);

  Stream<String> text(String name) async* {
    final e = _entries[name];
    if (e == null) throw _damaged;
    if (e.method != 0 && e.method != 8) throw _damaged;
    final raf = await _file.open();
    final Uint8List head;
    try {
      await raf.setPosition(e.offset);
      head = await raf.read(30);
    } finally {
      await raf.close();
    }
    if (head.length < 30) throw _damaged;
    final h = ByteData.sublistView(head);
    final data =
        e.offset +
        30 +
        h.getUint16(26, Endian.little) +
        h.getUint16(28, Endian.little);
    Stream<List<int>> bytes = _file.openRead(data, data + e.packed);
    if (e.method == 8) bytes = bytes.transform(ZLibDecoder(raw: true));
    yield* bytes.transform(utf8.decoder);
  }
}
