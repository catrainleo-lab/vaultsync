import 'dart:math';

/// Générateur de mots de passe cryptographiquement sûr.
class PasswordGenerator {
  static const String lower = 'abcdefghijklmnopqrstuvwxyz';
  static const String upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const String digits = '0123456789';
  static const String symbols = '!@#\$%^&*()-_=+[]{};:,.<>?/~';
  static const String ambiguous = 'Il1O0o';

  static String generate({
    int length = 20,
    bool useLower = true,
    bool useUpper = true,
    bool useDigits = true,
    bool useSymbols = true,
    bool avoidAmbiguous = false,
  }) {
    assert(length >= 4);
    var pool = '';
    final required = <String>[];
    void add(String chars, bool enabled) {
      if (!enabled) return;
      var filtered = chars;
      if (avoidAmbiguous) {
        filtered = chars.split('').where((c) => !ambiguous.contains(c)).join();
      }
      if (filtered.isEmpty) return;
      pool += filtered;
      required.add(filtered);
    }

    add(lower, useLower);
    add(upper, useUpper);
    add(digits, useDigits);
    add(symbols, useSymbols);
    if (pool.isEmpty) {
      throw ArgumentError('Au moins un type de caractère doit être activé.');
    }

    final rng = Random.secure();
    final chars = <String>[];
    for (final group in required) {
      chars.add(group[rng.nextInt(group.length)]);
    }
    while (chars.length < length) {
      chars.add(pool[rng.nextInt(pool.length)]);
    }
    // Mélange Fisher-Yates sécurisé pour éviter les motifs prévisibles.
    for (var i = chars.length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final tmp = chars[i];
      chars[i] = chars[j];
      chars[j] = tmp;
    }
    return chars.join();
  }

  /// Entropie approximative en bits, pour l'indicateur de robustesse.
  static double entropyBits({
    required int length,
    required bool useLower,
    required bool useUpper,
    required bool useDigits,
    required bool useSymbols,
    bool avoidAmbiguous = false,
  }) {
    var poolSize = 0;
    String strip(String s) => avoidAmbiguous
        ? s.split('').where((c) => !ambiguous.contains(c)).join()
        : s;
    if (useLower) poolSize += strip(lower).length;
    if (useUpper) poolSize += strip(upper).length;
    if (useDigits) poolSize += strip(digits).length;
    if (useSymbols) poolSize += strip(symbols).length;
    if (poolSize <= 1) return 0;
    return length * (log(poolSize) / ln2);
  }
}
