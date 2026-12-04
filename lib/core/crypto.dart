import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Format de coffre VaultSync v1.
///
/// - Dérivation de clé : Argon2id (résistante GPU/ASIC)
/// - Chiffrement : XChaCha20-Poly1305 (nonce 192 bits, AEAD)
/// - Les paramètres KDF + version sont liés au chiffrement via AAD
///   (toute falsification de l'en-tête invalide le déchiffrement).
class VaultCrypto {
  static const String magic = 'vaultsync';
  static const int formatVersion = 1;

  static const int defaultMemoryKib = 65536; // 64 MiB
  static const int defaultIterations = 3;
  static const int defaultParallelism = 2;

  static final Xchacha20 _xchacha = Xchacha20.poly1305Aead();
  static final Random _rng = Random.secure();

  static Uint8List _randomBytes(int length) =>
      Uint8List.fromList(List.generate(length, (_) => _rng.nextInt(256)));

  static String randomSaltB64() => base64Encode(_randomBytes(16));

  /// Chiffre le payload JSON (map) avec un mot de passe maître.
  static Future<Map<String, dynamic>> encryptVault({
    required Map<String, dynamic> payload,
    required String masterPassword,
    String? saltB64,
    int memoryKib = defaultMemoryKib,
    int iterations = defaultIterations,
    int parallelism = defaultParallelism,
  }) async {
    final salt = base64Decode(saltB64 ?? randomSaltB64());
    final key = await _deriveKey(
      masterPassword: masterPassword,
      salt: salt,
      memoryKib: memoryKib,
      iterations: iterations,
      parallelism: parallelism,
    );
    final nonce = _randomBytes(24);
    final aad = _aad(memoryKib, iterations, parallelism);
    final clearBytes = utf8.encode(jsonEncode(payload));

    final secretBox = await _xchacha.encrypt(
      clearBytes,
      secretKey: key,
      nonce: nonce,
      aad: aad,
    );

    return {
      'magic': magic,
      'format': formatVersion,
      'kdf': {
        'type': 'argon2id',
        'memoryKib': memoryKib,
        'iterations': iterations,
        'parallelism': parallelism,
        'salt': base64Encode(salt),
      },
      'cipher': 'xchacha20-poly1305',
      'nonce': base64Encode(nonce),
      'ciphertext': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    };
  }

  /// Déchiffre un coffre. Lève [VaultWrongPasswordException] si le mot de
  /// passe est incorrect ou si le fichier est corrompu/falsifié.
  static Future<Map<String, dynamic>> decryptVault({
    required Map<String, dynamic> envelope,
    required String masterPassword,
  }) async {
    if (envelope['magic'] != magic) {
      throw const FormatException('Ce fichier n\'est pas un coffre VaultSync.');
    }
    final kdf = envelope['kdf'] as Map<String, dynamic>;
    final memoryKib = kdf['memoryKib'] as int;
    final iterations = kdf['iterations'] as int;
    final parallelism = kdf['parallelism'] as int;
    final salt = base64Decode(kdf['salt'] as String);
    final nonce = base64Decode(envelope['nonce'] as String);
    final cipherText = base64Decode(envelope['ciphertext'] as String);
    final mac = Mac(base64Decode(envelope['mac'] as String));

    final key = await _deriveKey(
      masterPassword: masterPassword,
      salt: salt,
      memoryKib: memoryKib,
      iterations: iterations,
      parallelism: parallelism,
    );

    final List<int> clearBytes;
    try {
      clearBytes = await _xchacha.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: mac),
        secretKey: key,
        aad: _aad(memoryKib, iterations, parallelism),
      );
    } on SecretBoxAuthenticationError {
      throw const VaultWrongPasswordException();
    }

    return jsonDecode(utf8.decode(clearBytes)) as Map<String, dynamic>;
  }

  static Future<SecretKey> _deriveKey({
    required String masterPassword,
    required Uint8List salt,
    required int memoryKib,
    required int iterations,
    required int parallelism,
  }) {
    final argon2 = Argon2id(
      memory: memoryKib,
      parallelism: parallelism,
      iterations: iterations,
      hashLength: 32,
    );
    return argon2.deriveKeyFromPassword(
      password: masterPassword,
      nonce: salt,
    );
  }

  static List<int> _aad(int memoryKib, int iterations, int parallelism) =>
      utf8.encode('$magic|v$formatVersion|argon2id|m$memoryKib|t$iterations|p$parallelism');
}

class VaultWrongPasswordException implements Exception {
  const VaultWrongPasswordException();
  @override
  String toString() => 'Mot de passe maître incorrect ou coffre corrompu.';
}
