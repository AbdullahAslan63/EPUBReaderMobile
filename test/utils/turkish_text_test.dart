import 'package:epub_kutuphanesi/utils/turkish_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Türkçe büyük harfli başlık küçük harfle bulunur', () {
    expect(turkishSearchKey('IŞIK'), contains(turkishSearchKey('ışık')));
    expect(turkishSearchKey('İSTANBUL'), turkishSearchKey('istanbul'));
    expect(turkishSearchKey('Kâğıt'), turkishSearchKey('KAĞIT'));
    expect(turkishSearchKey('Mesnevî-i Nuriye'), 'mesnevi-i nuriye');
  });

  test('sıralama Türk alfabesini izler', () {
    final words = ['Zeytin', 'Çınar', 'İnce', 'Ihlamur', 'Cam', 'Şule', 'Su'];
    words.sort(turkishCompare);
    expect(words, ['Cam', 'Çınar', 'Ihlamur', 'İnce', 'Su', 'Şule', 'Zeytin']);
  });

  test('büyük harfe çevirirken i noktası korunur', () {
    expect(turkishUpper('ilim ışık'), 'İLİM IŞIK');
  });
}
