import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/crypto.dart';
import '../core/models.dart';
import '../services/github_sync_service.dart';
import '../services/local_store.dart';
import '../services/settings_service.dart';

enum AppPhase { loading, onboarding, locked, unlocked }

/// Contrôleur global de l'application.
class AppState extends ChangeNotifier {
  AppState({
    LocalVaultStore? localStore,
    SettingsService? settings,
    GitHubSyncService? sync,
  })  : localStore = localStore ?? LocalVaultStore(),
        settings = settings ?? SettingsService(),
        sync = sync ?? GitHubSyncService(settings: settings ?? SettingsService()) {
    _startAutoLockTimer();
  }

  final LocalVaultStore localStore;
  final SettingsService settings;
  final GitHubSyncService sync;

  AppPhase phase = AppPhase.loading;
  VaultData? vault;
  String? _masterPassword;
  bool _hasLocalVault = false;
  bool _syncConfigured = false;
  DateTime? lastSyncAt;
  String? lastSyncMessage;
  bool syncing = false;

  Duration autoLock = const Duration(minutes: 5);
  DateTime _lastActivity = DateTime.now();
  Timer? _autoLockTimer;

  bool get hasLocalVault => _hasLocalVault;
  bool get syncConfigured => _syncConfigured;
  bool get isUnlocked => phase == AppPhase.unlocked && vault != null;

  Future<void> bootstrap() async {
    _hasLocalVault = await localStore.exists();
    _syncConfigured = await settings.syncConfigured;
    lastSyncAt = await settings.lastSyncAt;
    final minutes = await settings.autoLockMinutes;
    autoLock = Duration(minutes: minutes);
    phase = _hasLocalVault ? AppPhase.locked : AppPhase.onboarding;
    notifyListeners();
  }

  // ---------- Session ----------

  void touchActivity() {
    _lastActivity = DateTime.now();
  }

  void _startAutoLockTimer() {
    _autoLockTimer?.cancel();
    _autoLockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (phase != AppPhase.unlocked) return;
      if (DateTime.now().difference(_lastActivity) >= autoLock) {
        lock();
      }
    });
  }

  Future<void> setAutoLockMinutes(int minutes) async {
    autoLock = Duration(minutes: minutes);
    await settings.setAutoLockMinutes(minutes);
    notifyListeners();
  }

  Future<void> createVault({
    required String masterPassword,
    VoidCallback? onSuccess,
  }) async {
    vault = await localStore.createVault(masterPassword: masterPassword);
    _masterPassword = masterPassword;
    _hasLocalVault = true;
    phase = AppPhase.unlocked;
    touchActivity();
    notifyListeners();
    onSuccess?.call();
  }

  Future<bool> unlock(String masterPassword) async {
    try {
      vault = await localStore.unlock(masterPassword: masterPassword);
    } on VaultWrongPasswordException {
      return false;
    } on FormatException {
      rethrow;
    }
    _masterPassword = masterPassword;
    phase = AppPhase.unlocked;
    touchActivity();
    notifyListeners();
    return true;
  }

  void lock() {
    localStore.lock();
    vault = null;
    _masterPassword = null;
    phase = AppPhase.locked;
    notifyListeners();
  }

  // ---------- Entrées ----------

  Future<void> addEntry(VaultEntry entry) async {
    vault!.entries.add(entry);
    await _persist();
  }

  Future<void> updateEntry(VaultEntry updated) async {
    final index = vault!.entries.indexWhere((e) => e.id == updated.id);
    if (index == -1) return;
    vault!.entries[index] = updated;
    await _persist();
  }

  Future<void> deleteEntry(String id) async {
    vault!.entries.removeWhere((e) => e.id == id);
    await _persist();
  }

  Future<void> _persist() async {
    await localStore.save(vault: vault!, masterPassword: _masterPassword!);
    touchActivity();
    notifyListeners();
  }

  // ---------- Presse-papiers ----------

  Timer? _clipboardTimer;

  Future<void> copyWithAutoClear(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    _clipboardTimer?.cancel();
    _clipboardTimer = Timer(const Duration(seconds: 45), () async {
      final current = await Clipboard.getData('text/plain');
      if (current?.text == value) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    });
  }

  // ---------- Synchro ----------

  Future<void> saveSyncConfig({
    required String repoInput,
    required String branch,
    required String filePath,
    required String pat,
  }) async {
    final repo = settings.parseRepoUrl(repoInput);
    if (repo == null) {
      throw const SyncException('Dépôt invalide. Format attendu : propriétaire/nom ou URL GitHub.');
    }
    final parts = repo.split('/');
    await settings.setSyncConfig(
      repoOwner: parts[0],
      repoName: parts[1],
      branch: branch,
      filePath: filePath,
    );
    await settings.setGithubPat(pat.trim());
    _syncConfigured = await settings.syncConfigured;
    notifyListeners();
  }

  Future<void> synchronizeNow() async {
    if (!isUnlocked || _masterPassword == null) {
      throw const SyncException('Déverrouille le coffre avant de synchroniser.');
    }
    syncing = true;
    lastSyncMessage = null;
    notifyListeners();
    try {
      final result = await sync.synchronize(
        local: vault!,
        masterPassword: _masterPassword!,
        encrypt: (merged) => localStore.encryptForSync(
          vault: merged,
          masterPassword: _masterPassword!,
        ),
      );
      await localStore.replace(
        envelope: result.envelope,
        vault: result.merged,
      );
      vault = result.merged;
      lastSyncAt = await settings.lastSyncAt;
      lastSyncMessage = result.hadRemote
          ? 'Synchronisé : fusion locale + distante effectuée.'
          : 'Coffre poussé sur GitHub (nouveau).';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _autoLockTimer?.cancel();
    _clipboardTimer?.cancel();
    super.dispose();
  }
}
