import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/crypto.dart';
import '../core/models.dart';

/// Stockage local du coffre, toujours chiffré au repos.
class LocalVaultStore {
  static const String fileName = 'vault.vaultsync';

  File? _file;
  VaultData? _cache;
  Map<String, dynamic>? _lastEnvelope;

  Future<File> _resolveFile() async {
    if (_file != null) return _file!;
    final dir = await getApplicationSupportDirectory();
    _file = File('${dir.path}/$fileName');
    return _file!;
  }

  Future<bool> exists() async {
    final file = await _resolveFile();
    return file.existsSync();
  }

  /// Crée un nouveau coffre local avec le mot de passe maître donné.
  Future<VaultData> createVault({
    required String masterPassword,
    int memoryKib = VaultCrypto.defaultMemoryKib,
    int iterations = VaultCrypto.defaultIterations,
    int parallelism = VaultCrypto.defaultParallelism,
  }) async {
    final vault = VaultData.initial();
    await _write(vault, masterPassword,
        memoryKib: memoryKib,
        iterations: iterations,
        parallelism: parallelism);
    return vault;
  }

  /// Charge et déchiffre le coffre local. Lève [VaultWrongPasswordException]
  /// si le mot de passe est incorrect.
  Future<VaultData> unlock({
    required String masterPassword,
    int memoryKib = VaultCrypto.defaultMemoryKib,
    int iterations = VaultCrypto.defaultIterations,
    int parallelism = VaultCrypto.defaultParallelism,
  }) async {
    if (_cache != null) return _cache!;
    final file = await _resolveFile();
    if (!file.existsSync()) {
      throw const FileSystemException('Aucun coffre local trouvé.');
    }
    final envelope = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final payload = await VaultCrypto.decryptVault(
      envelope: envelope,
      masterPassword: masterPassword,
    );
    _lastEnvelope = envelope;
    _cache = VaultData.fromPayload(payload);
    return _cache!;
  }

  VaultData? get cached => _cache;

  /// Écrit le coffre local (re-chiffré avec les mêmes paramètres KDF que
  /// l'enveloppe d'origine quand elles sont connues).
  Future<void> _write(
    VaultData vault,
    String masterPassword, {
    int? memoryKib,
    int? iterations,
    int? parallelism,
  }) async {
    final last = _lastEnvelope?['kdf'] as Map<String, dynamic>?;
    final m = memoryKib ?? last?['memoryKib'] as int? ?? VaultCrypto.defaultMemoryKib;
    final t = iterations ?? last?['iterations'] as int? ?? VaultCrypto.defaultIterations;
    final p = parallelism ?? last?['parallelism'] as int? ?? VaultCrypto.defaultParallelism;
    final kdf = _lastEnvelope?['kdf'] as Map<String, dynamic>?;

    final envelope = await VaultCrypto.encryptVault(
      payload: vault.toPayload(),
      masterPassword: masterPassword,
      saltB64: kdf?['salt'] as String?,
      memoryKib: m,
      iterations: t,
      parallelism: p,
    );
    final file = await _resolveFile();
    await file.writeAsString(jsonEncode(envelope), flush: true);
    _lastEnvelope = envelope;
    _cache = vault;
  }

  Future<void> save({
    required VaultData vault,
    required String masterPassword,
  }) =>
      _write(vault, masterPassword);

  Future<void> saveEncrypted({
    required Map<String, dynamic> envelope,
    required VaultData vault,
  }) async {
    final file = await _resolveFile();
    await file.writeAsString(jsonEncode(envelope), flush: true);
    _lastEnvelope = envelope;
    _cache = vault;
  }

  Future<Map<String, dynamic>?> readEnvelope() async {
    if (_lastEnvelope != null) return _lastEnvelope;
    final file = await _resolveFile();
    if (!file.existsSync()) return null;
    _lastEnvelope = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    return _lastEnvelope;
  }

  /// Verrouille la session : le coffre en clair quitte la mémoire.
  void lock() {
    _cache = null;
  }

  /// Remplace entièrement le coffre local (fusion synchronisée).
  Future<void> replace({
    required Map<String, dynamic> envelope,
    required VaultData vault,
  }) =>
      saveEncrypted(envelope: envelope, vault: vault);

  /// Re-chiffre un coffre fusionné avec les mêmes paramètres KDF et le même
  /// sel que l'enveloppe actuelle (déterministe pour la synchro).
  Future<Map<String, dynamic>> encryptForSync({
    required VaultData vault,
    required String masterPassword,
  }) async {
    final current = await readEnvelope();
    final kdf = current?['kdf'] as Map<String, dynamic>?;
    return VaultCrypto.encryptVault(
      payload: vault.toPayload(),
      masterPassword: masterPassword,
      saltB64: kdf?['salt'] as String?,
      memoryKib: kdf?['memoryKib'] as int? ?? VaultCrypto.defaultMemoryKib,
      iterations: kdf?['iterations'] as int? ?? VaultCrypto.defaultIterations,
      parallelism: kdf?['parallelism'] as int? ?? VaultCrypto.defaultParallelism,
    );
  }
}
