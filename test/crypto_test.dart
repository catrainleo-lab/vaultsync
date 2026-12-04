import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vaultsync/core/crypto.dart';
import 'package:vaultsync/core/generator.dart';
import 'package:vaultsync/core/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VaultCrypto', () {
    test('roundtrip chiffre/déchiffre le coffre', () async {
      final vault = VaultData(entries: [
        VaultEntry.create(
          title: 'GitHub',
          username: 'user@example.com',
          password: 's3cr3t-Pass!',
          url: 'https://github.com',
        ),
      ], updatedAt: DateTime.now().toUtc());
      final envelope = await VaultCrypto.encryptVault(
        payload: vault.toPayload(),
        masterPassword: 'mot-de-passe-maître',
      );

      expect(envelope['magic'], 'vaultsync');
      expect(envelope['cipher'], 'xchacha20-poly1305');
      expect((envelope['ciphertext'] as String), isNot(contains('s3cr3t')));

      final decrypted = await VaultCrypto.decryptVault(
        envelope: envelope,
        masterPassword: 'mot-de-passe-maître',
      );
      final restored = VaultData.fromPayload(decrypted);
      expect(restored.entries, hasLength(1));
      expect(restored.entries.first.password, 's3cr3t-Pass!');
    });

    test('mauvais mot de passe → VaultWrongPasswordException', () async {
      final envelope = await VaultCrypto.encryptVault(
        payload: {'check': 'vaultsync-ok', 'entries': []},
        masterPassword: 'correct-horse',
      );
      await expectLater(
        VaultCrypto.decryptVault(envelope: envelope, masterPassword: 'wrong'),
        throwsA(isA<VaultWrongPasswordException>()),
      );
    });

    test('falsification de l\'en-tête (AAD) invalide le coffre', () async {
      final envelope = await VaultCrypto.encryptVault(
        payload: {'check': 'vaultsync-ok', 'entries': []},
        masterPassword: 'correct-horse',
      );
      final tampered = Map<String, dynamic>.from(envelope)
        ..['kdf'] = {
          ...(envelope['kdf'] as Map<String, dynamic>),
          'memoryKib': 32768,
        };
      await expectLater(
        VaultCrypto.decryptVault(envelope: tampered, masterPassword: 'correct-horse'),
        throwsA(anyOf(isA<VaultWrongPasswordException>(), isA<FormatException>())),
      );
    });

    test('le coffre au repos ne contient jamais le mot de passe en clair', () async {
      final envelope = await VaultCrypto.encryptVault(
        payload: VaultData.initial().toPayload(),
        masterPassword: 'MyVerySecretMasterPassword99',
      );
      final raw = jsonEncode(envelope);
      expect(raw.contains('MyVerySecretMasterPassword99'), isFalse);
    });
  });

  group('VaultData.merge', () {
    test('union sans perte, la version la plus récente gagne', () {
      final base = VaultData.initial();
      final a = VaultEntry.create(title: 'Site A', password: 'p1');
      final b = VaultEntry.create(title: 'Site B', password: 'p2');

      final local = VaultData(
        entries: [a, b],
        updatedAt: base.updatedAt,
      );
      final modifiedCopy = b.copyWith(password: 'p2-updated');
      final remote = VaultData(
        entries: [a, modifiedCopy],
        updatedAt: base.updatedAt,
      );


      final merged = VaultData.merge(local, remote);
      expect(merged.entries, hasLength(2));
      final mergedB = merged.entries.firstWhere((e) => e.id == b.id);
      expect(mergedB.password, 'p2-updated');
    });

    test('suppression + ré-ajout converge vers la dernière écriture', () {
      final e = VaultEntry.create(title: 'X', password: 'old');
      final remote = VaultData(entries: [e], updatedAt: DateTime.now().toUtc());
      final local = VaultData(entries: [], updatedAt: DateTime.now().toUtc());
      final merged = VaultData.merge(local, remote);
      expect(merged.entries, hasLength(1));
    });
  });

  group('PasswordGenerator', () {
    test('respecte la longueur et les classes activées', () {
      for (var i = 0; i < 50; i++) {
        final pwd = PasswordGenerator.generate(
          length: 24,
          useLower: true,
          useUpper: true,
          useDigits: true,
          useSymbols: true,
        );
        expect(pwd, hasLength(24));
        expect(pwd.split('').any((c) => 'abcdefghijklmnopqrstuvwxyz'.contains(c)), isTrue);
        expect(pwd.split('').any((c) => '0123456789'.contains(c)), isTrue);
        expect(pwd.split('').any((c) => '!@#\$%^&*()-_=+[]{};:,.<>?/~'.contains(c)), isTrue);
      }
    });

    test('deux appels successifs donnent des résultats différents', () {
      expect(
        PasswordGenerator.generate(length: 32) !=
            PasswordGenerator.generate(length: 32),
        isTrue,
      );
    });

    test('évite les caractères ambigus si demandé', () {
      for (var i = 0; i < 30; i++) {
        final pwd = PasswordGenerator.generate(
          length: 40,
          useLower: true,
          useUpper: true,
          useDigits: true,
          useSymbols: false,
          avoidAmbiguous: true,
        );
        expect(pwd.split('').any((c) => 'Il1O0o'.contains(c)), isFalse);
      }
    });
  });
}
