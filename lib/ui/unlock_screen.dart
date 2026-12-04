import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/generator.dart';
import '../state/app_state.dart';

/// Écran de création de coffre (première ouverture) et de déverrouillage.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key});

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  double get _strength {
    final bits = PasswordGenerator.entropyBits(
      length: _passwordController.text.length,
      useLower: true,
      useUpper: true,
      useDigits: true,
      useSymbols: true,
    );
    return (bits / 128).clamp(0.0, 1.0);
  }

  Future<void> _submit() async {
    final state = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!state.hasLocalVault) {
        if (_passwordController.text.length < 8) {
          throw 'Le mot de passe maître doit faire au moins 8 caractères.';
        }
        if (_passwordController.text != _confirmController.text) {
          throw 'Les deux mots de passe ne correspondent pas.';
        }
        await state.createVault(masterPassword: _passwordController.text);
      } else {
        final ok = await state.unlock(_passwordController.text);
        if (!ok) throw 'Mot de passe incorrect.';
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final creating = !context.watch<AppState>().hasLocalVault;
    final theme = Theme.of(context);

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AutofillGroup(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.enhanced_encryption,
                      size: 72, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(
                    'VaultSync',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    creating
                        ? 'Crée ton coffre chiffré (Argon2id + XChaCha20-Poly1305)'
                        : 'Coffre chiffré — entre ton mot de passe maître',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _passwordController,
                    obscureText: _obscure,
                    autofocus: !creating,
                    autofillHints: creating
                        ? const [AutofillHints.newPassword]
                        : const [AutofillHints.password],
                    onSubmitted: (_) => _busy ? null : _submit(),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Mot de passe maître',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  if (creating) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: _strength, minHeight: 6),
                    const SizedBox(height: 4),
                    Text(
                      _strengthLabel(_strength),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _confirmController,
                      obscureText: _obscure,
                      autofillHints: const [AutofillHints.newPassword],
                      onSubmitted: (_) => _busy ? null : _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Confirmer le mot de passe maître',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Ce mot de passe ne quitte jamais cet appareil et ne peut pas être '
                      'récupéré. Seule la version chiffrée du coffre est synchronisée.',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _busy ? null : _submit,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.lock_open),
                    label: Text(creating ? 'Créer le coffre' : 'Déverrouiller'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _strengthLabel(double value) {
    if (_passwordController.text.isEmpty) return '';
    if (value < 0.35) return 'Robustesse : faible';
    if (value < 0.6) return 'Robustesse : moyenne';
    if (value < 0.85) return 'Robustesse : forte';
    return 'Robustesse : excellente';
  }
}
