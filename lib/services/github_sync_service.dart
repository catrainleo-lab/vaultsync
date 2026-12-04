import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/crypto.dart';
import '../core/models.dart';
import 'settings_service.dart';

/// Synchro du coffre chiffré via l'API Contents de GitHub.
///
/// GitHub ne voit jamais qu'un blob chiffré (XChaCha20-Poly1305) : le PAT
/// donne un accès dépôt, jamais au contenu en clair.
class GitHubSyncService {
  GitHubSyncService({required this.settings});

  final SettingsService settings;
  final http.Client _client = http.Client();

  Uri _contentsUri(String repo, String path, String branch) => Uri.parse(
      'https://api.github.com/repos/$repo/contents/$path?ref=$branch');

  /// Pull → fusion déterministe → push (avec reprise sur conflit 409).
  ///
  /// [encrypt] reconstruit l'enveloppe chiffrée du coffre fusionné avec les
  /// mêmes paramètres KDF que le coffre local.
  Future<SyncResult> synchronize({
    required VaultData local,
    required String masterPassword,
    required Future<Map<String, dynamic>> Function(VaultData merged) encrypt,
  }) async {
    final owner = await settings.repoOwner;
    final name = await settings.repoName;
    final pat = await settings.githubPat;
    if (owner.isEmpty || name.isEmpty) {
      throw const SyncException('Synchro non configurée : renseigne le dépôt GitHub.');
    }
    if (pat.isEmpty) {
      throw const SyncException('Jeton GitHub (PAT) manquant.');
    }
    final repo = '$owner/$name';
    final branch = await settings.branch;
    final path = await settings.filePath;

    var merged = local;
    var remoteEnvelope = await _fetch(repo, path, branch, pat);

    if (remoteEnvelope != null) {
      final remote = await _decrypt(remoteEnvelope, masterPassword);
      merged = VaultData.merge(local, remote);
    }

    for (var attempt = 0; attempt < 3; attempt++) {
      final envelope = await encrypt(merged);
      final pushed = await _put(
        repo: repo,
        path: path,
        branch: branch,
        pat: pat,
        envelope: envelope,
        sha: remoteEnvelope?['sha'] as String?,
      );
      if (pushed) {
        await settings.setLastSyncAt(DateTime.now().toUtc());
        return SyncResult(
          merged: merged,
          envelope: envelope,
          hadRemote: remoteEnvelope != null,
        );
      }
      // Conflit : quelqu'un a poussé entre-temps → pull, merge, retry.
      remoteEnvelope = await _fetch(repo, path, branch, pat);
      if (remoteEnvelope != null) {
        final remote = await _decrypt(remoteEnvelope, masterPassword);
        merged = VaultData.merge(merged, remote);
      }
    }
    throw const SyncException('Conflit persistant : réessaie dans un instant.');
  }

  Future<VaultData> _decrypt(Map<String, dynamic> envelope, String masterPassword) {
    return VaultCrypto.decryptVault(
      envelope: envelope,
      masterPassword: masterPassword,
    ).then(VaultData.fromPayload);
  }

  Future<Map<String, dynamic>?> _fetch(
      String repo, String path, String branch, String pat) async {
    final response = await _client.get(
      _contentsUri(repo, path, branch),
      headers: SettingsService.githubHeaders(pat),
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode == 401) {
      throw const SyncException('PAT refusé par GitHub (401) : vérifie le jeton.');
    }
    if (response.statusCode == 403) {
      throw const SyncException(
          'Accès refusé (403) : le PAT doit avoir "Contents: read and write" sur ce dépôt.');
    }
    if (response.statusCode != 200) {
      throw SyncException('GitHub a répondu ${response.statusCode} : ${_message(response)}');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final content = (body['content'] as String).replaceAll('\n', '');
    final decoded = utf8.decode(base64Decode(content), allowMalformed: false);
    final envelope = jsonDecode(decoded) as Map<String, dynamic>;
    envelope['sha'] = body['sha'];
    return envelope;
  }

  Future<bool> _put({
    required String repo,
    required String path,
    required String branch,
    required String pat,
    required Map<String, dynamic> envelope,
    required String? sha,
  }) async {
    final body = <String, dynamic>{
      'message': 'chore(vault): synchronisation du coffre chiffré',
      'content': SettingsService.encodeContent(envelope),
      'branch': branch,
    };
    if (sha != null) body['sha'] = sha;

    final response = await _client.put(
      Uri.parse('https://api.github.com/repos/$repo/contents/$path'),
      headers: {...SettingsService.githubHeaders(pat), 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (response.statusCode == 200 || response.statusCode == 201) return true;
    if (response.statusCode == 409) return false;
    if (response.statusCode == 401) {
      throw const SyncException('PAT refusé par GitHub (401) : vérifie le jeton.');
    }
    if (response.statusCode == 403) {
      throw const SyncException(
          'Accès refusé (403) : le PAT doit avoir "Contents: read and write" sur ce dépôt.');
    }
    throw SyncException('GitHub a répondu ${response.statusCode} : ${_message(response)}');
  }

  /// Test de connexion : vérifie PAT + dépôt accessibles.
  Future<String> testConnection() async {
    final owner = await settings.repoOwner;
    final name = await settings.repoName;
    final pat = await settings.githubPat;
    final response = await _client.get(
      Uri.parse('https://api.github.com/repos/$owner/$name'),
      headers: SettingsService.githubHeaders(pat),
    );
    if (response.statusCode == 200) {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return body['full_name'] as String;
    }
    if (response.statusCode == 401) {
      throw const SyncException('PAT refusé (401) : jeton invalide ou expiré.');
    }
    if (response.statusCode == 404) {
      throw const SyncException(
          'Dépôt introuvable (404) : le PAT doit inclure ce dépôt (fine-grained) ou avoir le scope repo.');
    }
    throw SyncException('GitHub a répondu ${response.statusCode} : ${_message(response)}');
  }

  String _message(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return (body['message'] as String?) ?? response.body;
    } on FormatException {
      return response.body;
    }
  }
}

class SyncResult {
  const SyncResult({
    required this.merged,
    required this.envelope,
    required this.hadRemote,
  });

  final VaultData merged;
  final Map<String, dynamic> envelope;
  final bool hadRemote;
}

class SyncException implements Exception {
  const SyncException(this.message);
  final String message;
  @override
  String toString() => message;
}
