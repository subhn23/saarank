// Every database is opened here, so that none is written unencrypted.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart';

/// 64 hex digits, set once at start-up. Null only in tests of other things.
String? databaseKey;

/// 256 random bits.
String newDatabaseKey() {
  final random = Random.secure();
  return List.generate(
    32,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

// Plain SQLite ignores `PRAGMA key`, which would silently store plaintext.
void _requireCipher(Database db) {
  if (db.select('PRAGMA cipher').isEmpty) {
    throw StateError('This build of SQLite cannot encrypt.');
  }
}

// "raw:" uses the key as it is. A passphrase would be stretched on every open,
// which is slow, and a random key does not need it.
String _raw(String key) => "'raw:$key'";

Database openDatabase(String path, {OpenMode mode = OpenMode.readWriteCreate}) {
  final db = sqlite3.open(path, mode: mode);
  final key = databaseKey;
  if (key == null) return db;
  try {
    _requireCipher(db);
    db.execute('PRAGMA key = ${_raw(key)}');
    return db;
  } catch (_) {
    db.close();
    rethrow;
  }
}

/// [Isolate.run] with the key, which another isolate does not otherwise have.
Future<T> runIsolated<T>(FutureOr<T> Function() work) =>
    Isolate.run(_withKey(databaseKey, work));

FutureOr<T> Function() _withKey<T>(String? key, FutureOr<T> Function() work) =>
    () {
      databaseKey = key;
      return work();
    };

bool isPlaintextDatabase(File file) {
  final handle = file.openSync();
  try {
    return String.fromCharCodes(handle.readSync(16)) == 'SQLite format 3\u0000';
  } finally {
    handle.closeSync();
  }
}

/// Encrypts a dataset saved by an earlier version. Works on a copy and swaps it
/// in only once it opens with the key, so a failure loses nothing.
void encryptDatabaseFile(File file) {
  final key = databaseKey!;
  // Opening it rolls back a write that was interrupted, so the copy is whole.
  sqlite3.open(file.path)
    ..select('SELECT count(*) FROM sqlite_master')
    ..close();
  final copy = file.copySync('${file.path}.encrypting');
  try {
    var db = sqlite3.open(copy.path);
    try {
      _requireCipher(db);
      db.execute('PRAGMA rekey = ${_raw(key)}');
    } finally {
      db.close();
    }
    db = openDatabase(copy.path, mode: OpenMode.readOnly);
    try {
      db.select('SELECT count(*) FROM sqlite_master');
    } finally {
      db.close();
    }
    copy.renameSync(file.path);
  } finally {
    if (copy.existsSync()) copy.deleteSync();
  }
}

Iterable<File> _plainDatabases(Directory directory) => directory.existsSync()
    ? directory.listSync().whereType<File>().where(
        (f) => f.path.endsWith('.db') && isPlaintextDatabase(f),
      )
    : const [];

bool hasEncryptedDatabases(Directory directory) =>
    directory.existsSync() &&
    directory.listSync().whereType<File>().any(
      (f) => f.path.endsWith('.db') && !isPlaintextDatabase(f),
    );

bool hasPlainDatabases(Directory directory) =>
    _plainDatabases(directory).isNotEmpty;

/// Encrypts every dataset in [directory] that is not encrypted yet.
void encryptPlainDatabases(Directory directory) =>
    _plainDatabases(directory).toList().forEach(encryptDatabaseFile);
