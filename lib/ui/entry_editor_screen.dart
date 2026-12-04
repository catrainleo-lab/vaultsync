import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/generator.dart';
import '../core/models.dart';
import '../state/app_state.dart';

/// Éditeur d'entrée : création ou modification.
class EntryEditorScreen extends StatefulWidget {
  const EntryEditorScreen({super.key, this.existing});

  final VaultEntry? existing;

  @override
  State<EntryEditorScreen> createState() => _EntryEditorScreenState();
}

class _EntryEditorScreenState extends State<EntryEditorScreen> {
  late final TextEditingController _title;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _url;
  late final TextEditingController _notes;
  bool _obscure = true;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _title = TextEditingController(text: e?.title ?? '');
    _username = TextEditingController(text: e?.username ?? '');
    _password = TextEditingController(text: e?.password ?? '');
    _url = TextEditingController(text: e?.url ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _username.dispose();
    _password.dispose();
    _url.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Le titre est obligatoire.')),
      );
      return;
    }
    final state = context.read<AppState>();
    if (_isEditing) {
      await state.updateEntry(widget.existing!.copyWith(
        title: title,
        username: _username.text,
        password: _password.text,
        url: _url.text.trim(),
        notes: _notes.text,
      ));
    } else {
      await state.addEntry(VaultEntry.create(
        title: title,
        username: _username.text,
        password: _password.text,
        url: _url.text.trim(),
        notes: _notes.text,
      ));
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Modifier l\'entrée' : 'Nouvelle entrée'),
        actions: [
          IconButton(
            tooltip: 'Enregistrer',
            icon: const Icon(Icons.check),
            onPressed: _save,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Titre (site ou service) *',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.label_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _username,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(
              labelText: 'Identifiant / e-mail',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: _obscure,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Mot de passe',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.key_outlined),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Afficher / masquer',
                    icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                  IconButton(
                    tooltip: 'Copier',
                    icon: const Icon(Icons.copy),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await context.read<AppState>().copyWithAutoClear(_password.text);
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Copié (effacé dans 45 s)')),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Générer',
                    icon: const Icon(Icons.casino_outlined),
                    onPressed: _openGenerator,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            textInputAction: TextInputAction.next,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'URL',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.link),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Notes',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(_isEditing ? 'Enregistrer' : 'Ajouter'),
          ),
        ],
      ),
    );
  }

  Future<void> _openGenerator() async {
    final generated = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const GeneratorSheet(),
    );
    if (generated != null && mounted) {
      setState(() {
        _password.text = generated;
        _obscure = false;
      });
    }
  }
}

/// Générateur de mots de passe (bottom sheet).
class GeneratorSheet extends StatefulWidget {
  const GeneratorSheet({super.key});

  @override
  State<GeneratorSheet> createState() => _GeneratorSheetState();
}

class _GeneratorSheetState extends State<GeneratorSheet> {
  double _length = 20;
  bool _upper = true;
  bool _digits = true;
  bool _symbols = true;
  bool _avoidAmbiguous = false;
  String _generated = '';

  @override
  void initState() {
    super.initState();
    _regenerate();
  }

  void _regenerate() {
    setState(() {
      _generated = PasswordGenerator.generate(
        length: _length.round(),
        useLower: true,
        useUpper: _upper,
        useDigits: _digits,
        useSymbols: _symbols,
        avoidAmbiguous: _avoidAmbiguous,
      );
    });
  }

  double get _entropy {
    return PasswordGenerator.entropyBits(
      length: _length.round(),
      useLower: true,
      useUpper: _upper,
      useDigits: _digits,
      useSymbols: _symbols,
      avoidAmbiguous: _avoidAmbiguous,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bits = _entropy;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        top: 8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Générateur de mot de passe',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              _generated,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '≈ ${bits.toStringAsFixed(0)} bits d\'entropie',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('Longueur'),
              Expanded(
                child: Slider(
                  value: _length,
                  min: 8,
                  max: 64,
                  divisions: 56,
                  label: _length.round().toString(),
                  onChanged: (value) {
                    _length = value;
                    _regenerate();
                  },
                ),
              ),
              Text('${_length.round()}'),
            ],
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Majuscules (A-Z)'),
            value: _upper,
            onChanged: (value) {
              _upper = value;
              _regenerate();
            },
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Chiffres (0-9)'),
            value: _digits,
            onChanged: (value) {
              _digits = value;
              _regenerate();
            },
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Symboles (!@#…)'),
            value: _symbols,
            onChanged: (value) {
              _symbols = value;
              _regenerate();
            },
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Éviter les caractères ambigus (I l 1 O 0 o)'),
            value: _avoidAmbiguous,
            onChanged: (value) {
              _avoidAmbiguous = value;
              _regenerate();
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _regenerate,
                icon: const Icon(Icons.refresh),
                label: const Text('Régénérer'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, _generated),
                  icon: const Icon(Icons.check),
                  label: const Text('Utiliser'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
