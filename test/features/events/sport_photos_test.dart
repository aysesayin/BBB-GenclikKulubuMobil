import 'dart:io';

import 'package:bbb_genclik_kulubu_app/features/events/widgets/sport_photos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? photo(String category, {String sport = '', String icon = 'calendar'}) =>
      SportPhotos.of(sport: sport, icon: icon, category: category)?.split('/').last;

  test('canlıdaki her etkinlik kategorisinin fotoğrafı var', () {
    const expected = {
      'Doğa ve Macera Etkinlikleri': 'yuruyus.webp',
      'Doğa Yürüyüşü': 'yuruyus.webp',
      'Eğlence Etkinlikleri': 'eglence.webp',
      'Gençlik Kampı': 'kamp.webp',
      'Kariyer Atölyeleri': 'kariyer.webp',
      'Kültür - Sanat Etkinlikleri': 'kultur_sanat.webp',
      'Oryantiring Yarışması': 'oryantiring.webp',
      'Şehirdışı Gezi': 'sehir_disi_gezi.webp',
      'Şehiriçi Gezi': 'sehir_ici_gezi.webp',
      'ŞEHİR İÇİ GEZİ': 'sehir_ici_gezi.webp',
      'Teknik Etkinlikler': 'teknik.webp',
      'Teknoloji ve Bilim Etkinlikleri': 'bilim.webp',
      'Zumba / Egzersiz Etkinliği': 'zumba.webp',
    };
    for (final e in expected.entries) {
      expect(photo(e.key), e.value, reason: e.key);
    }
  });

  test('spor dalı kategoriden önce gelir, kategori yoksa ikona bakılır', () {
    expect(photo('Eğlence Etkinlikleri', sport: 'basketbol'), 'basketbol.webp');
    expect(photo('', icon: 'compass'), 'oryantiring.webp');
    expect(photo('', icon: 'mountain'), 'yuruyus.webp');
    expect(photo('Bilinmeyen tür'), isNull);
  });

  test('her fotoğraf yolu gerçek bir dosya', () {
    const categories = [
      'Doğa', 'Eğlence', 'Kamp', 'Kariyer', 'Kültür', 'Oryantiring', 'Şehirdışı Gezi', 'Şehiriçi Gezi', 'Teknik', //
      'Bilim', 'Zumba',
    ];
    for (final c in categories) {
      final path = SportPhotos.of(sport: '', category: c)!;
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });
}
