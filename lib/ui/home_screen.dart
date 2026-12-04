import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../state/app_state.dart';
import 'entry_editor_screen.dart';
import 'sync_settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final vault = state.vault!;
    final entries = vault.entries.where((e) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return e.title.toLowerCase().contains(q) ||
          e.username.toLowerCase().contains(q) ||
          e.url.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: (_) => state.touchActivity(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('VaultSync'),
          actions: [
            IconButton(
              tooltip: 'Synchroniser',
              icon: state.syncing
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.sync),
              onPressed: state.syncing ? null : () => _sync(context),
            ),
            IconButton(
              tooltip: 'Réglages',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SyncSettingsScreen()),
              ),
            ),
            IconButton(
              tooltip: 'Verrouiller',
              icon: const Icon(Icons.lock_outline),
              onPressed: () => context.read<AppState>().lock(),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'Rechercher…',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            Expanded(
              child: entries.isEmpty
                  ? _EmptyState(hasEntries: vault.entries.isNotEmpty)
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: entries.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) =>
                          _EntryTile(entry: entries[index]),
                    ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const EntryEditorScreen()),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Entrée'),
        ),
      ),
    );
  }

  Future<void> _sync(BuildContext context) async {
    final state = context.read<AppState>();
    if (!state.syncConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Configure d\'abord la synchro GitHub (icône ⚙️).')),
      );
      return;
    }
    try {
      await state.synchronizeNow();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.lastSyncMessage ?? 'Synchronisé.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).colorScheme.error,
          content: Text('Échec de synchro : $e'),
        ),
      );
    }
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasEntries});

  final bool hasEntries;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            hasEntries ? Icons.search_off : Icons.enhanced_encryption_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(hasEntries
              ? 'Aucun résultat pour cette recherche'
              : 'Ton coffre est vide.\nAjoute ta première entrée avec le bouton +.'),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final VaultEntry entry;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return ListTile(
      leading: CircleAvatar(
        child: Text(entry.title.isEmpty ? '?' : entry.title[0].toUpperCase()),
      ),
      title: Text(entry.title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: entry.username.isEmpty ? null : Text(entry.username),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => EntryEditorScreen(existing: entry)),
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (value) async {
          if (value == 'copyUser' && entry.username.isNotEmpty) {
            await state.copyWithAutoClear(entry.username);
            if (context.mounted) _snack(context, 'Identifiant copié (effacé dans 45 s)');
          } else if (value == 'copyPassword' && entry.password.isNotEmpty) {
            await state.copyWithAutoClear(entry.password);
            if (context.mounted) _snack(context, 'Mot de passe copié (effacé dans 45 s)');
          } else if (value == 'delete') {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text('Supprimer « ${entry.title} » ?'),
                content: const Text('Cette action est définitive après synchronisation.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Annuler'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Supprimer'),
                  ),
                ],
              ),
            );
            if (confirmed == true && context.mounted) {
              await context.read<AppState>().deleteEntry(entry.id);
            }
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(value: 'copyUser', child: Text('Copier l\'identifiant')),
          const PopupMenuItem(value: 'copyPassword', child: Text('Copier le mot de passe')),
          const PopupMenuDivider(),
          const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
        ],
      ),
    );
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
