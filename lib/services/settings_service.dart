import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Réglages non sensibles (SharedPreferences) + secret (coffre sécurisé de
/// l'OS : Keystore Android / DPAPI Windows) pour le jeton GitHub.
class SettingsService {
  static const _kRepoOwner = 'sync.repoOwner';
  static const _kRepoName = 'sync.repoName';
  static const _kBranch = 'sync.branch';
  static const _kFilePath = 'sync.filePath';
  static const _kLastSync = 'sync.lastSyncAt';
  static const _kAutoLockMinutes = 'session.autoLockMinutes';
  static const _kPat = 'sync.githubPat';

  static const String defaultFilePath = 'vaultsync/vault.vaultsync';
  static const String defaultBranch = 'main';

  SharedPreferences? _prefs;
  final FlutterSecureStorage _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<SharedPreferences> get prefs async => _prefs ??= await SharedPreferences.getInstance();

  Future<String> get repoOwner async => (await prefs).getString(_kRepoOwner) ?? '';
  Future<String> get repoName async => (await prefs).getString(_kRepoName) ?? '';
  Future<String> get branch async => (await prefs).getString(_kBranch) ?? defaultBranch;
  Future<String> get filePath async => (await prefs).getString(_kFilePath) ?? defaultFilePath;
  Future<int> get autoLockMinutes async => (await prefs).getInt(_kAutoLockMinutes) ?? 5;
  Future<DateTime?> get lastSyncAt async {
    final ms = (await prefs).getInt(_kLastSync);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> setSyncConfig({
    required String repoOwner,
    required String repoName,
    required String branch,
    required String filePath,
  }) async {
    final p = await prefs;
    await p.setString(_kRepoOwner, repoOwner.trim());
    await p.setString(_kRepoName, repoName.trim());
    await p.setString(_kBranch, branch.trim().isEmpty ? defaultBranch : branch.trim());
    await p.setString(_kFilePath, filePath.trim().isEmpty ? defaultFilePath : filePath.trim());
  }

  Future<void> setAutoLockMinutes(int minutes) async =>
      (await prefs).setInt(_kAutoLockMinutes, minutes);

  Future<void> setLastSyncAt(DateTime at) async =>
      (await prefs).setInt(_kLastSync, at.millisecondsSinceEpoch);

  Future<String> get githubPat async => await _secure.read(key: _kPat) ?? '';
  Future<void> setGithubPat(String pat) =>
      pat.isEmpty ? _secure.delete(key: _kPat) : _secure.write(key: _kPat, value: pat);

  Future<bool> get syncConfigured async =>
      (await repoOwner).isNotEmpty && (await repoName).isNotEmpty && (await githubPat).isNotEmpty;

  String? parseRepoUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^(?:https?://)?(?:www\.)?github\.com/([^/]+)/([^/#?]+?)(?:\.git)?/?$')
        .firstMatch(trimmed);
    if (match != null) return '${match.group(1)}/${match.group(2)}';
    if (RegExp(r'^[\w.-]+/[\w.-]+$').hasMatch(trimmed)) return trimmed;
    return null;
  }

  static Map<String, String> githubHeaders(String pat) => {
        'Authorization': 'Bearer $pat',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'vaultsync-app',
      };

  static String encodeContent(Map<String, dynamic> envelope) =>
      base64Encode(utf8.encode(jsonEncode(envelope)));
}
