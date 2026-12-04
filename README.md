# VaultSync

Gestionnaire de mots de passe **chiffré de bout en bout**, disponible pour **Android (APK)** et **Windows (exe portable)**, avec **synchronisation via un dépôt GitHub privé**.

## Chiffrement

Le coffre n'est **jamais** stocké ni transmis en clair :

| Composant | Choix |
|---|---|
| Dérivation de clé | **Argon2id** — 64 MiB, 3 itérations, parallélisme 2, sel aléatoire 128 bits |
| Chiffrement | **XChaCha20-Poly1305** (AEAD, nonce aléatoire 192 bits) |
| Clé | 256 bits dérivée du mot de passe maître, uniquement en mémoire pendant la session |
| Intégrité | Les paramètres KDF et la version de format sont liés au chiffrement via **AAD** : toute falsification de l'en-tête invalide le déchiffrement |
| Presse-papiers | Effacé automatiquement 45 s après copie |
| Session | Verrouillage automatique après inactivité (réglable, 5 min par défaut) |

Le mot de passe maître ne quitte jamais l'appareil et **ne peut pas être récupéré**. GitHub ne voit qu'un blob illisible.

## Synchronisation via GitHub

Principe : un **dépôt GitHub privé** sert de coffre distant. Les apps Android et Windows poussent/tirent le fichier chiffré `vault.vaultsync` via l'API GitHub (Contents API) avec un **Personal Access Token (PAT)**.

Fusion sans perte : à chaque synchro, les deux versions sont fusionnées entrée par entrée (la plus récente gagne), avec reprise automatique en cas de conflit.

### Configuration (une fois par appareil)

1. **Crée un dépôt privé** sur GitHub (ex. `moncompte/mon-coffre`), il peut être vide.
2. Crée un **PAT fine-grained** : *Settings → Developer settings → Fine-grained tokens* :
   - Repository access : **uniquement le dépôt privé** choisi ;
   - Permissions : **Contents → Read and write** ;
   - Une expiration raisonnable (1 an).
3. Dans l'app : ⚙️ **Réglages → Synchronisation GitHub** :
   - Dépôt : `moncompte/mon-coffre` (ou l'URL complète) ;
   - Branche : `main` ;
   - Fichier : `vaultsync/vault.vaultsync` ;
   - Colle le PAT (stocké dans le coffre sécurisé de l'OS : Keystore Android / DPAPI Windows).
4. Clique **Enregistrer et tester**, puis **Synchroniser**.

> Le dépôt de code (`vaultsync`) et le dépôt-coffre peuvent être deux dépôts différents — c'est même recommandé. Le dépôt-coffre **doit être privé**.

## Installer l'application

Les builds sont produits automatiquement par **GitHub Actions** à chaque push :

- **Android** : artifact `vaultsync-android` → `app-release.apk` (installe en autorisant les sources inconnues).
- **Windows** : artifact `vaultsync-windows` → `vaultsync-windows-portable.zip` (exécutable portable, rien à installer).

Aller dans l'onglet **Actions** du dépôt → run le plus récent → *Artifacts*.

## Développement

```bash
flutter pub get
flutter analyze
flutter test
flutter run                 # lance sur l'appareil connecté
flutter build apk --release
flutter build windows --release
```

Structure :

```
lib/
  core/        crypto (Argon2id + XChaCha20-Poly1305), modèles, générateur
  services/    stockage local, réglages, synchro GitHub (Contents API)
  state/       contrôleur global (session, auto-lock, synchro)
  ui/          déverrouillage, liste, éditeur, générateur, réglages
```
