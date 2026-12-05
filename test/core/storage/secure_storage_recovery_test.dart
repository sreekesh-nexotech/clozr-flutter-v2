import 'package:clozrapp/core/storage/remembered_email.dart';
import 'package:clozrapp/core/storage/secure_storage_recovery.dart';
import 'package:clozrapp/core/storage/token_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FlutterSecureStorage {}

/// What flutter_secure_storage threw on UAT-12 / UAT-1A once the encrypted
/// prefs outlived their Keystore key.
final _badDecrypt = PlatformException(
  code: 'Exception encountered',
  message: 'read',
  details: 'javax.crypto.BadPaddingException: error:1e000065:Cipher '
      'functions:OPENSSL_internal:BAD_DECRYPT\n'
      '\tat com.android.org.conscrypt.NativeCrypto.EVP_CipherFinal_ex',
);

void main() {
  late _MockStorage storage;

  setUp(() {
    storage = _MockStorage();
    when(() => storage.deleteAll()).thenAnswer((_) async {});
  });

  test('classifies the decrypt failure, and only that', () {
    expect(isUnreadableSecureStore(_badDecrypt), isTrue);
    expect(
        isUnreadableSecureStore(PlatformException(
            code: 'Exception encountered',
            message: 'read',
            details: 'javax.crypto.AEADBadTagException')),
        isTrue);
    expect(isUnreadableSecureStore(PlatformException(code: 'channel-error')),
        isFalse);
    expect(isUnreadableSecureStore(StateError('BAD_DECRYPT')), isFalse);
  });

  test('TokenStorage.init: wipes the store and comes up logged out', () async {
    when(() => storage.read(key: any(named: 'key'))).thenThrow(_badDecrypt);
    final tokens = TokenStorage(storage);

    await tokens.init();

    expect(tokens.hasSession, isFalse);
    expect(tokens.accessToken, isNull);
    expect(tokens.refreshToken, isNull);
    verify(() => storage.deleteAll()).called(greaterThanOrEqualTo(1));
  });

  test('TokenStorage.init: a readable store is untouched', () async {
    when(() => storage.read(key: 'auth_access_token'))
        .thenAnswer((_) async => 'a');
    when(() => storage.read(key: 'auth_refresh_token'))
        .thenAnswer((_) async => 'r');
    final tokens = TokenStorage(storage);

    await tokens.init();

    expect(tokens.hasSession, isTrue);
    verifyNever(() => storage.deleteAll());
  });

  test('TokenStorage.init: other platform failures still propagate', () async {
    when(() => storage.read(key: any(named: 'key')))
        .thenThrow(PlatformException(code: 'channel-error'));
    expect(TokenStorage(storage).init(), throwsA(isA<PlatformException>()));
  });

  test('a wipe that itself fails still reads as empty', () async {
    when(() => storage.read(key: any(named: 'key'))).thenThrow(_badDecrypt);
    when(() => storage.deleteAll()).thenThrow(_badDecrypt);
    expect(await readSecureOrReset(storage, 'k', owner: 'test'), isNull);
  });

  test('RememberedEmail.read: undecryptable store reads as nothing saved',
      () async {
    when(() => storage.read(key: any(named: 'key'))).thenThrow(_badDecrypt);
    expect(await RememberedEmail(storage).read(), isNull);
    verify(() => storage.deleteAll()).called(1);
  });
}
