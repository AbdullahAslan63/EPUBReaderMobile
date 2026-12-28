/// Türkçe metin karşılaştırması. Dart'ın `toLowerCase()` işlevi yerelden
/// bağımsızdır; "IŞIK" için "işik" üretir ve arama sonucu kaçar.
const _folds = <String, String>{
  'I': 'i',
  'İ': 'i',
  'ı': 'i',
  'î': 'i',
  'Î': 'i',
  'Â': 'a',
  'â': 'a',
  'Û': 'u',
  'û': 'u',
  'Ü': 'u',
  'ü': 'u',
  'Ö': 'o',
  'ö': 'o',
  'Ş': 's',
  'ş': 's',
  'Ç': 'c',
  'ç': 'c',
  'Ğ': 'g',
  'ğ': 'g',
  '’': "'",
  '‘': "'",
  'ʼ': "'",
};

/// Arama anahtarı: büyük/küçük harf, Türkçe harf ve şapka farkını yok sayar.
/// "ışık", "IŞIK" ve "isik" aynı anahtara düşer.
String turkishSearchKey(String input) {
  final out = StringBuffer();
  for (final rune in input.runes) {
    // Birleşen aksan işaretleri (ör. "i" + U+0307).
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    final char = String.fromCharCode(rune);
    out.write(_folds[char] ?? char.toLowerCase());
  }
  return out.toString().trim();
}

const _alphabet = 'aâbcçdefgğhıiîjklmnoöpqrsştuûüvwxyz';

String _turkishLower(String input) =>
    input.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

/// Türk alfabesine göre sıralama (ç, c'den; ı, i'den ayrı ve önce).
int turkishCompare(String a, String b) {
  final left = _turkishLower(a);
  final right = _turkishLower(b);
  final length = left.length < right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    if (left[i] == right[i]) continue;
    final li = _alphabet.indexOf(left[i]);
    final ri = _alphabet.indexOf(right[i]);
    if (li >= 0 && ri >= 0) return li.compareTo(ri);
    if (li >= 0) return 1;
    if (ri >= 0) return -1;
    return left.codeUnitAt(i).compareTo(right.codeUnitAt(i));
  }
  return left.length.compareTo(right.length);
}

/// Türkçe büyük harf ("i" → "İ").
String turkishUpper(String input) =>
    input.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
