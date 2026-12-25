/// Uygulama ekranlarının sitedeki adresleri: sayfa üstü slider (`GET icerik/slider?yol=`) panelde site sayfalarına
/// atanır, ekran kendi karşılığını sorar. Hesap, sepet, ödeme, giriş, kayıt ve başvuru ekranlarının burada yeri yok:
/// oralarda slider gösterilmez, istek de atılmaz (sözleşme `docs/entegrasyon/mobil-slider.md` §2).
abstract final class SliderPaths {
  static const home = 'ekran:anasayfa';
  static const buan = 'ekran:buan';
  static const opportunities = '/firsatlar';
  static const events = '/etkinlikler';
  static const facilities = '/tesisler';
  static const pools = '/havuzlar';
  static const sportsSchools = '/spor-okullari';
  static const tennis = '/tenis';
  static const news = '/haberler';
  static const announcements = '/duyurular';
  static const faq = '/sss';

  /// Detay adresleri. Slug bilinmiyorsa kimlik verilir: üst sayfanın ataması yine kapsar (panelde "Alt sayfalarda da
  /// göster" kapalıysa kapsamaz); liste adresi sorulsaydı yalnız listeye atanan slider detayda da çıkardı.
  static String opportunity({required String slug, required String id}) => '$opportunities/${_part(slug, id)}';
  static String facility(String slug) => '$facilities/${Uri.encodeComponent(slug)}';
  static String branch(String slug) => '/branslar/${Uri.encodeComponent(slug)}';

  /// Programın sitede açıldığı sayfa: yüzme havuz, tenis tenis, spor okulu spor okulu akışında; diğerleri `/programlar`.
  static String program({String slug = '', required String id, String sport = '', String facilitySlug = '', bool sportsSchool = false}) {
    final part = _part(slug, id);
    final root = switch (sport) {
      'yuzme' => pools,
      'tenis' => tennis,
      _ => sportsSchool ? sportsSchools : null,
    };
    return root == null || facilitySlug.isEmpty ? '/programlar/$part' : '$root/${Uri.encodeComponent(facilitySlug)}/$part';
  }

  static String _part(String slug, String id) => Uri.encodeComponent(slug.isEmpty ? id : slug);
}
