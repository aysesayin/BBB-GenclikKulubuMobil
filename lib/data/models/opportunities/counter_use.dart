/// Kasada okutma (karar 0010, `KASADA_QR`): firma yetkilisi kasada dönen bir QR gösterir, vatandaş okutur.
///
/// QR içeriği bir site adresidir: `https://<site>/firsat-okut#f=<fırsat>&y=<yetkili>&k=<16 karakter>`. Kod sunucu
/// loglarına düşmesin diye fragment'tadır. Kamerası çalışmayan kullanıcı yetkilinin ekranındaki 6 haneli kısa kodu
/// girer: o zaman yalnız [k] gönderilir.
class CounterCode {
  const CounterCode({required this.k, this.f, this.y});

  /// 6 haneli kısa kod (yetkilinin ekranında).
  const CounterCode.short(String code) : this(k: code);

  final String? f, y;
  final String k;

  static const path = '/firsat-okut';
  static final _shortCode = RegExp(r'^\d{6}$');

  bool get isShort => f == null;

  Map<String, String> toJson() => {'f': ?f, 'y': ?y, 'k': k};

  /// Okunan metin kasada okutma QR'ı mı? Yalnız sitenin kökeni ([siteUrl]) ve `/firsat-okut` yolu kabul edilir;
  /// fragment'ta `f`, `y`, `k` üçü de dolu olmalı. Değilse null (kart/tesis QR'ı olabilir).
  static CounterCode? tryParse(String raw, {required String siteUrl}) {
    final uri = Uri.tryParse(raw.trim());
    final site = Uri.tryParse(siteUrl);
    if (uri == null || site == null || !uri.hasScheme) return null;
    if (uri.scheme != site.scheme || uri.host.toLowerCase() != site.host.toLowerCase() || uri.port != site.port) return null;
    if (uri.path.replaceAll(RegExp(r'/+$'), '') != path) return null;
    final Map<String, String> q;
    try {
      q = Uri.splitQueryString(uri.fragment);
    } on FormatException {
      return null;
    }
    final f = q['f']?.trim(), y = q['y']?.trim(), k = q['k']?.trim();
    if (f == null || f.isEmpty || y == null || y.isEmpty || k == null || k.isEmpty) return null;
    return CounterCode(f: f, y: y, k: k);
  }

  /// Kısa kod girişi: boşluklar atılır; 6 rakam değilse null.
  static CounterCode? tryShort(String input) {
    final code = input.replaceAll(RegExp(r'\s'), '');
    return _shortCode.hasMatch(code) ? CounterCode.short(code) : null;
  }
}

/// `POST firsatlar/okut` 200 yanıtı. [buanReward] doluysa kazanım birkaç saniye içinde Bursa Hesabı'na yazılır;
/// kutlama `buan/kutlamalar` akışında gelir. [repeat]: aynı QR penceresinde ikinci okutma, ilk sonuç döndü.
class CounterUse {
  const CounterUse({
    required this.useId,
    required this.opportunityId,
    required this.title,
    required this.partnerName,
    required this.usedAt,
    this.discountLabel = '',
    this.buanReward,
    this.repeat = false,
  });

  final String useId, opportunityId, title, partnerName, discountLabel;
  final DateTime usedAt;
  final int? buanReward;
  final bool repeat;
}
