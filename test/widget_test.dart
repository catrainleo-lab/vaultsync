import 'package:flutter_test/flutter_test.dart';
import 'package:vaultsync/core/generator.dart';

void main() {
  test('générateur : longueur et entropie minimales', () {
    final pwd = PasswordGenerator.generate(length: 16);
    expect(pwd, hasLength(16));
    expect(
      PasswordGenerator.entropyBits(
        length: 16,
        useLower: true,
        useUpper: true,
        useDigits: true,
        useSymbols: true,
      ),
      greaterThan(80),
    );
  });
}
