import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../monitoring/app_monitoring.dart';

/// Whether [error] is flutter_secure_storage reporting that what it holds can
/// no longer be decrypted.
///
/// On Android the values are encrypted with a Keystore key that never leaves
/// the device. When the encrypted prefs file outlives that key — restored
/// from a Google backup or a device-to-device transfer, carried over a
/// reinstall, or after the Keystore was reset — every read fails with
/// `BadPaddingException … BAD_DECRYPT` (UAT-12, UAT-1A) or a sibling
/// key/tag error. Nothing in the store is recoverable at that point.
bool isUnreadableSecureStore(Object error) {
  if (error is! PlatformException) return false;
  final text = '${error.code} ${error.message ?? ''} ${error.details ?? ''}';
  const markers = [
    'BAD_DECRYPT',
    'BadPaddingException',
    'AEADBadTagException',
    'UnrecoverableKeyException',
    'KeyPermanentlyInvalidatedException',
    'InvalidKeyException',
  ];
  return markers.any(text.contains);
}

/// Reads [key], treating an undecryptable store as empty.
///
/// On a decrypt failure the whole store is wiped (its contents are lost
/// anyway, and a wipe lets the next write start a fresh, readable file) and
/// null is returned, so callers fall back to "nothing saved" — for the tokens,
/// that is the login screen. Recorded as a breadcrumb, not an error: it is an
/// environment fact, not a defect, and the user simply signs in again. Any
/// other failure is rethrown.
Future<String?> readSecureOrReset(FlutterSecureStorage storage, String key,
    {required String owner}) async {
  try {
    return await storage.read(key: key);
  } on PlatformException catch (error) {
    if (!isUnreadableSecureStore(error)) rethrow;
    await resetUnreadableSecureStore(storage, owner: owner);
    return null;
  }
}

/// Wipes an undecryptable secure store and leaves a breadcrumb.
Future<void> resetUnreadableSecureStore(FlutterSecureStorage storage,
    {required String owner}) async {
  AppMonitoring.breadcrumb(
    'Secure storage unreadable (keystore key lost); wiped',
    category: 'storage',
    data: {'owner': owner},
  );
  try {
    await storage.deleteAll();
  } on PlatformException {
    // A store that cannot be read may refuse a wipe too; reads still return
    // null through [readSecureOrReset], and the next successful write
    // replaces the file.
  }
}
