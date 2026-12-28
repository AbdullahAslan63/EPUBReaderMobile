import 'package:epub_kutuphanesi/utils/pack_shelves.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('boş kitaplık raf üretmez', () {
    expect(packShelves([], maxWidth: 300), isEmpty);
  });

  test('sıra korunur ve hiçbir raf taşmaz', () {
    final widths = [for (var i = 0; i < 40; i++) 48.0 + (i * 7) % 29];
    final shelves = packShelves(widths, maxWidth: 320, gap: 3);
    expect(shelves.expand((row) => row), List.generate(40, (i) => i));
    for (final row in shelves) {
      final used =
          row.fold(0.0, (sum, i) => sum + widths[i]) + 3 * (row.length - 1);
      expect(used, lessThanOrEqualTo(320));
    }
  });

  test('tam sığan öğe aynı rafta kalır', () {
    expect(packShelves([50, 50], maxWidth: 103, gap: 3), [
      [0, 1],
    ]);
    expect(packShelves([50, 50], maxWidth: 102, gap: 3), [
      [0],
      [1],
    ]);
  });

  test('raftan geniş öğe kendi rafını alır', () {
    expect(packShelves([40, 500, 40], maxWidth: 200), [
      [0],
      [1],
      [2],
    ]);
  });
}
