import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/db.dart';

const _storage = FlutterSecureStorage(
  // The default wipes the store after a read error, which would throw away
  // the only key to the data.
  aOptions: AndroidOptions(resetOnError: false),
  // The other keychain needs an entitlement that ties the app to one Mac.
  mOptions: MacOsOptions(usesDataProtectionKeychain: false),
);

const _name = 'database_key';

/// The key for the databases, kept by the system: Android keystore, macOS
/// keychain, Windows credential protection or the Linux keyring. Throws if the
/// system's store cannot be used.
///
/// A key is made only if [create] is true. Pass false when encrypted data
/// exists, so that a key which is merely out of reach is never written over.
Future<String> loadDatabaseKey({required bool create}) async {
  final saved = await _storage.read(key: _name);
  if (saved != null) return saved;
  if (!create) throw StateError('The key to the saved data is missing.');
  final made = newDatabaseKey();
  await _storage.write(key: _name, value: made);
  // Never encrypt with a key that cannot be read back.
  if (await _storage.read(key: _name) != made) {
    throw const FileSystemException('The key could not be saved.');
  }
  return made;
}
