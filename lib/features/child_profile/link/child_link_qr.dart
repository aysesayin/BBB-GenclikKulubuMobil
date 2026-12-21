/// "Çocuk profili kur" QR yükünün çözümü (sözleşme `mobil-cocuk-profili.md` §3.1; site `utils/cocukProfili.ts`
/// `qrYukuCoz` ile aynı kural): `gkcocuk:{sürüm}:{baglamaId 32 hex}:{kod 6 rakam}`.
sealed class ChildQrParse {
  const ChildQrParse();
}

/// Geçerli sürüm 1 yükü. [linkId] sunucunun JSON'da beklediği tireli GUID biçimidir (`8-4-4-4-12`, küçük harf).
final class ChildQrValid extends ChildQrParse {
  const ChildQrValid({required this.linkId, required this.code});

  final String linkId, code;

  @override
  bool operator ==(Object other) => other is ChildQrValid && other.linkId == linkId && other.code == code;

  @override
  int get hashCode => Object.hash(linkId, code);

  @override
  String toString() => 'ChildQrValid($linkId)';
}

/// `gkcocuk:` öneki var ama sürüm bilinmiyor: "Uygulamayı güncelleyin".
final class ChildQrOutdated extends ChildQrParse {
  const ChildQrOutdated();
}

/// Bu uygulamanın QR'ı değil ya da bozuk: yok sayılır (okuyucu ipucu gösterir).
final class ChildQrInvalid extends ChildQrParse {
  const ChildQrInvalid();
}

abstract final class ChildLinkQr {
  static const prefix = 'gkcocuk:';
  static const version = '1';

  static final _hex32 = RegExp(r'^[0-9a-fA-F]{32}$');
  static final _code6 = RegExp(r'^[0-9]{6}$');

  /// Okunan metni çözer; baştaki/sondaki boşluk yok sayılır, başka her sapma [ChildQrInvalid].
  static ChildQrParse parse(String? raw) {
    final payload = (raw ?? '').trim();
    if (!payload.startsWith(prefix)) return const ChildQrInvalid();
    final parts = payload.substring(prefix.length).split(':');
    if (parts.first != version) return parts.first.isEmpty ? const ChildQrInvalid() : const ChildQrOutdated();
    if (parts.length != 3 || !_hex32.hasMatch(parts[1]) || !_code6.hasMatch(parts[2])) return const ChildQrInvalid();
    return ChildQrValid(linkId: dashedId(parts[1]), code: parts[2]);
  }

  /// 32 haneli tiresiz kimlik → `8-4-4-4-12`.
  static String dashedId(String hex32) {
    final h = hex32.toLowerCase();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// Elle yazılan koddaki boşluk ve tireler atılır ("482 913" → "482913").
  static String cleanCode(String raw) => raw.replaceAll(RegExp(r'[^0-9]'), '');

  static bool isCode(String code) => _code6.hasMatch(code);
}
