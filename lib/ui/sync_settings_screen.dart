import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/github_sync_service.dart';
import '../state/app_state.dart';

/// Réglages : synchro GitHub (dépôt privé + PAT) et verrouillage auto.
class SyncSettingsScreen extends StatefulWidget {
  const SyncSettingsScreen({super.key});

  @override
  State<SyncSettingsScreen> createState() => _SyncSettingsScreenState();
}

class _SyncSettingsScreenState extends State<SyncSettingsScreen> {
  final _repoController = TextEditingController();
  final _branchController = TextEditingController();
  final _pathController = TextEditingController();
  final _patController = TextEditingController();
  bool _busy = false;
  String? _message;
  Color _messageColor = Colors.green;
  int _autoLockMinutes = 5;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    final owner = await state.settings.repoOwner;
    final name = await state.settings.repoName;
    final branch = await state.settings.branch;
    final path = await state.settings.filePath;
    final autoLock = await state.settings.autoLockMinutes;
    if (!mounted) return;
    setState(() {
      _repoController.text = owner.isEmpty ? '' : '$owner/$name';
      _branchController.text = branch;
      _pathController.text = path;
      _autoLockMinutes = autoLock;
    });
  }

  @override
  void dispose() {
    _repoController.dispose();
    _branchController.dispose();
    _pathController.dispose();
    _patController.dispose();
    super.dispose();
  }

  void _show(String message, {Color? color}) {
    setState(() {
      _message = message;
      _messageColor = color ?? Theme.of(context).colorScheme.primary;
    });
  }

  Future<void> _saveAndTest() async {
    final state = context.read<AppState>();
    setState(() => _busy = true);
    try {
      await state.saveSyncConfig(
        repoInput: _repoController.text,
        branch: _branchController.text,
        filePath: _pathController.text,
        pat: _patController.text,
      );
      final fullName = await state.sync.testConnection();
      if (!mounted) return;
      _show('Connecté à $fullName. Le coffre sera synchronisé avec ce dépôt.');
    } on SyncException catch (e) {
      if (!mounted) return;
      _show(e.message, color: Theme.of(context).colorScheme.error);
    } catch (e) {
      if (!mounted) return;
      _show('Erreur réseau : $e', color: Theme.of(context).colorScheme.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    final state = context.read<AppState>();
    setState(() => _busy = true);
    try {
      await state.synchronizeNow();
      if (!mounted) return;
      _show(state.lastSyncMessage ?? 'Synchronisé.');
    } on SyncException catch (e) {
      if (!mounted) return;
      _show(e.message, color: Theme.of(context).colorScheme.error);
    } catch (e) {
      if (!mounted) return;
      _show('Erreur : $e', color: Theme.of(context).colorScheme.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Synchronisation GitHub', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'Le coffre est chiffré sur l\'appareil avant tout envoi : GitHub ne '
            'stocke qu\'un blob illisible. Utilise un dépôt PRIVÉ + un Personal '
            'Access Token (fine-grained, accès "Contents: read and write" limité '
            'à ce dépôt).',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _repoController,
            decoration: const InputDecoration(
              labelText: 'Dépôt (propriétaire/nom ou URL)',
              hintText: 'moncompte/mon-coffre-vaultsync',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.folder_copy_outlined),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _branchController,
                  decoration: const InputDecoration(
                    labelText: 'Branche',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _pathController,
                  decoration: const InputDecoration(
                    labelText: 'Fichier du coffre',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _patController,
            obscureText: true,
            decoration: InputDecoration(
              labelText: state.syncConfigured
                  ? 'Nouveau PAT (laisser vide pour conserver l\'actuel)'
                  : 'Personal Access Token (PAT)',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.vpn_key_outlined),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : _saveAndTest,
                  icon: const Icon(Icons.cloud_sync_outlined),
                  label: const Text('Enregistrer et tester'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _syncNow,
                  icon: const Icon(Icons.sync),
                  label: const Text('Synchroniser'),
                ),
              ),
            ],
          ),
          if (state.lastSyncAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Dernière synchro : ${state.lastSyncAt!.toLocal()}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_message!, style: TextStyle(color: _messageColor)),
            ),
          const Divider(height: 40),
          Text('Sécurité', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Verrouillage automatique'),
            subtitle: Text('Après $_autoLockMinutes minute(s) d\'inactivité'),
            trailing: SizedBox(
              width: 120,
              child: DropdownButtonFormField<int>(
                value: _autoLockMinutes,
                items: const [1, 3, 5, 10, 15, 30]
                    .map((m) => DropdownMenuItem(value: m, child: Text('$m min')))
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    context.read<AppState>().setAutoLockMinutes(value);
                    setState(() => _autoLockMinutes = value);
                  }
                },
              ),
            ),
          ),
          const ListTile(
            leading: Icon(Icons.enhanced_encryption),
            title: Text('Chiffrement du coffre'),
            subtitle: Text('Argon2id (64 MiB, t=3) + XChaCha20-Poly1305'),
          ),
          const ListTile(
            leading: Icon(Icons.content_paste_off),
            title: Text('Presse-papiers'),
            subtitle: Text('Effacé automatiquement 45 s après copie'),
          ),
          const Divider(height: 40),
          Text('Comment créer ton PAT', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            '1. Sur GitHub : Settings → Developer settings → Fine-grained tokens.\n'
            '2. "Generate new token", sélectionne UNIQUEMENT le dépôt privé qui '
            'servira de coffre.\n'
            '3. Permissions : Contents → Read and write.\n'
            '4. Colle le jeton ci-dessus : il est stocké dans le coffre sécurisé '
            'de l\'OS (Keystore Android / DPAPI Windows), jamais dans le coffre.',
          ),
        ],
      ),
    );
  }
}
