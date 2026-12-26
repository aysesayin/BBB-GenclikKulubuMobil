import '../../l10n/l10n.dart';

/// Yalnız görselden oluşan bağlantının ekran okuyucudaki adı (site `useGorselBaglantisi.ts`): alt metin, yoksa
/// bağlantının gittiği yer ("Bağlantı: Havuzlar").
String imageLinkName(AppLocalizations l, String address, {String? alt}) {
  final own = alt?.trim() ?? '';
  return own.isNotEmpty ? own : l.icrImageLink(_targetName(l, address));
}

/// Sitenin menüsünde ve alt bilgisinde adı olan sayfalar → `icrLinkTarget` seçeneği.
const _pages = {
  '/': 'home',
  '/kayit': 'signUp',
  '/hesabim': 'account',
  '/hizmetler': 'services',
  '/havuzlar': 'pools',
  '/spor-okullari': 'sportsSchools',
  '/tenis': 'tennis',
  '/etkinlikler': 'events',
  '/tesisler': 'facilities',
  '/firsatlar': 'opportunities',
  '/kurumsal': 'about',
  '/iletisim': 'contact',
  '/uyelik-rehberi': 'membershipGuide',
  '/yasal/kayit-sartlari': 'termsRegistration',
  '/yasal/gizlilik-politikasi': 'privacy',
  '/yasal/kvkk-aydinlatma': 'kvkk',
  '/yasal/saglik-beyani': 'health',
  '/yasal/kvkk-acik-riza': 'explicitConsent',
};

String _targetName(AppLocalizations l, String address) {
  final path = address.split(RegExp('[?#]')).first;
  if (_pages[path] case final page?) return l.icrLinkTarget(page);
  if (address.toLowerCase().startsWith('https:')) {
    final host = Uri.tryParse(address)?.host ?? '';
    return host.isEmpty ? address : host.replaceFirst(RegExp(r'^www\.'), '');
  }
  // Sayfa ve tesis adresi slug'dır: "/sayfa/yaz-kayitlari" → "yaz kayitlari".
  return path.split('/').where((s) => s.isNotEmpty).lastOrNull?.replaceAll('-', ' ') ?? path;
}
