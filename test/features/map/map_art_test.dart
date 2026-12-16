import 'package:bbb_genclik_kulubu_app/core/widgets/category_art.dart';
import 'package:bbb_genclik_kulubu_app/data/models/map/map_pin.dart';
import 'package:bbb_genclik_kulubu_app/features/map/utils/map_art.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// Haritadaki renkli çizimler: yer, etkinlik ve fırsat iğnesi ile kategori çipi doğru çizimi alır; her çizim çözülür.
void main() {
  MapPin pin(MapLayer layer, String name, {String icon = 'pin', String categoryId = ''}) =>
      MapPin(id: name, layer: layer, name: name, lat: 40.19, lng: 29.06, categoryId: categoryId, icon: icon);
  String place(String name, String icon) => MapArt.ofPin(pin(MapLayer.places, name, icon: icon));
  String event(String name, {String? category}) =>
      MapArt.ofPin(pin(MapLayer.events, name, icon: 'calendar'), categoryLabel: category);
  String opportunity(String name, {String categoryId = '', String? category}) =>
      MapArt.ofPin(pin(MapLayer.opportunities, name, icon: 'tag', categoryId: categoryId), categoryLabel: category);

  test('yer: tesis türü; spor tesisi ve gençlik merkezinde branş adından', () {
    expect(place('Bursa Şehir Tiyatrosu', 'theatre'), 'theatre');
    expect(place('Kozahan', 'museum'), 'museum');
    expect(place('Tophane Sanat Galerisi', 'gallery'), 'gallery');
    expect(place('Aşık Veysel Gençlik Merkezi', 'youth'), 'building');
    expect(place('Millet Gençlik Spor Merkezi', 'youth'), 'complex');
    expect(place('Orhaneli Göynükbelen Kampı', 'youth'), 'camp');
    // Canlıda çizim türü veriden gelir (PlaceMappers.facilityArt): aynen kullanılır.
    expect(place('Hüdavendigar Spor Tesisleri', 'tennis'), 'tennis');
    expect(place('Millet Gençlik ve Spor Merkezi', 'complex'), 'complex');
    expect(place('Fethiye Spor Kompleksi', 'sport'), 'ball');
    expect(place('Atıcılar Okçuluk Tesisi', 'sport'), 'target');
    expect(place('Kültürpark Yüzme Havuzu', 'sport'), 'pool');
    expect(place('İNEGÖL TENİS KORTLARI', 'sport'), 'tennis');
    expect(MapArt.place('youth', 'Gürsu Yarı Olimpik Havuz'), 'pool');
    expect(MapArt.place('bilinmeyen', 'Ad'), 'pin');
  });

  test('etkinlik: önce adı, sonra kategorisi, yoksa takvim', () {
    expect(event('Gençlik Konseri'), 'music');
    expect(event('Uludağ Doğa Yürüyüşü'), 'nature');
    expect(event('Kozahan Fotoğraf Yürüyüşü'), 'gallery');
    expect(event('Arduino ile ilk robotun'), 'science');
    expect(event("Kariyer Atölyesi: İlk CV'n"), 'idea');
    expect(event('Kampüs Kariyer Günü'), 'idea');
    expect(event('Gençlik Kampı'), 'camp');
    expect(event('Parkta Zumba'), 'ball');
    expect(event('Gençlere Prova Ziyareti'), 'theatre');
    expect(event('Hafta Sonu Programı', category: 'Doğa Yürüyüşü'), 'nature');
    expect(event('Hafta Sonu Programı'), 'calendar');
  });

  test('fırsat: sunucu kategorisi, yoksa adı, yoksa indirim etiketi', () {
    expect(opportunity('Mavi %10', categoryId: 'ULASIM'), 'bus');
    expect(opportunity('Mavi %10', categoryId: 'TEKNOLOJI'), 'phone');
    expect(opportunity('Mavi %10', categoryId: 'GUZELLIK'), 'sparkle');
    expect(opportunity('Kitap Durağı %20', categoryId: 'sosyal'), 'book');
    expect(opportunity('[Kafe adı] %10'), 'food');
    expect(opportunity('Extrempark %25'), 'game');
    expect(opportunity('BURULAŞ öğrenci kart'), 'bus');
    expect(opportunity('Dil okulu %15'), 'cap');
    expect(opportunity('Mavi %10'), 'tag');
  });

  test('kategori çipi: katmana göre', () {
    MapCategory c(String id, String label) => MapCategory(id: id, label: label);
    expect(MapArt.ofCategory(MapLayer.places, c('genclik-merkezi', 'Gençlik Merkezi')), 'building');
    expect(MapArt.ofCategory(MapLayer.places, c('spor', 'Spor')), 'ball');
    expect(MapArt.ofCategory(MapLayer.places, c('kultur', 'Kültür')), 'museum');
    expect(MapArt.ofCategory(MapLayer.places, c('tiyatro', 'Tiyatro')), 'theatre');
    expect(MapArt.ofCategory(MapLayer.places, c('genclik', 'Gençlik')), 'building');
    expect(MapArt.ofCategory(MapLayer.places, c('brans-yuzme', 'Yüzme')), 'pool');
    expect(MapArt.ofCategory(MapLayer.places, c('brans-tenis', 'Tenis')), 'tennis');
    expect(MapArt.ofCategory(MapLayer.places, c('brans-okculuk', 'Okçuluk')), 'target');
    expect(MapArt.ofCategory(MapLayer.places, c('brans-kamp', 'Kamp')), 'camp');
    expect(MapArt.ofCategory(MapLayer.events, c('01a2-uuid', 'Kariyer Atölyeleri')), 'idea');
    expect(MapArt.ofCategory(MapLayer.events, c('01a2-uuid', 'Gençlik Kampı')), 'camp');
    expect(MapArt.ofCategory(MapLayer.events, c('01a2-uuid', 'Diğer')), 'calendar');
    expect(MapArt.ofCategory(MapLayer.opportunities, c('YEMEK', 'Yemek')), 'food');
    expect(MapArt.ofCategory(MapLayer.opportunities, c('YENI', 'Yeni')), 'tag');
  });

  test('her çizim anahtarının resmi var', () {
    const kinds = [
      'building', 'complex', 'ball', 'target', 'pool', 'tennis', 'theatre', 'museum', 'gallery', 'social', //
      'calendar', 'music', 'nature', 'camp', 'idea', 'cap', 'science', //
      'bus', 'game', 'food', 'book', 'phone', 'sparkle', 'health', 'bag', 'globe', 'tag', 'pin',
    ];
    expect(CategoryArt.svgs.keys.toSet(), kinds.toSet());
  });

  testWidgets('her çizim hatasız çözülür ve kare', (tester) async {
    await tester.runAsync(() async {
      for (final MapEntry(:key, :value) in CategoryArt.svgs.entries) {
        final info = await vg.loadPicture(SvgStringLoader(value), null);
        expect(info.size.width, greaterThan(0), reason: key);
        expect(info.size.width, info.size.height, reason: key);
        info.picture.dispose();
      }
    });
  });
}
