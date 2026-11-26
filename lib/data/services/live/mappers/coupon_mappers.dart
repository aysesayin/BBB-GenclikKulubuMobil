import '../../../models/profile/coupon.dart';

/// Canlı Bakiye DTO'ları → kupon/cüzdan modelleri. Kaynak: `BakiyemDto`, `KuponDto`, `BakiyeHareketDto`.
abstract final class CouponMappers {
  /// `GET bakiyem` + `GET kuponlarim` → [CouponWallet]. Bakiye TL cüzdandır, kuponlar ayrı listedir.
  static CouponWallet wallet(Map<String, dynamic> bakiye, List<Map<String, dynamic>> kuponlar) =>
      CouponWallet(balance: _n(bakiye['bakiye']), items: kuponlar.map(coupon).toList());

  /// `KuponDto`: {id, kod, tip (TUTAR|YUZDE), deger, kapsam, hedef, gecerlilikBaslangic, gecerlilikBitis,
  /// aciklama, kullanilabilirMi, kullanilamamaSebebi}.
  // TODO(varsayım): "kullanıldı" bilgisi DTO'da ayrı değil; `kullanilabilirMi=false` → used, sebep `source`a eklenir.
  static Coupon coupon(Map<String, dynamic> j) {
    final usable = j['kullanilabilirMi'] == true;
    final reason = j['kullanilamamaSebebi'] as String?;
    final desc = (j['aciklama'] as String?)?.trim() ?? '';
    return Coupon(
      id: _s(j['id']),
      title: desc.isNotEmpty ? desc : _s(j['kod']),
      kind: kind(j['tip'] as String?),
      value: _n(j['deger']),
      source: [if (desc.isNotEmpty) desc, if (!usable && reason != null && reason.isNotEmpty) reason].join(' · '),
      code: j['kod'] as String?,
      expiresAt: _date(j['gecerlilikBitis']),
      used: !usable,
    );
  }

  /// `GET bakiye/hareketler` öğesi (BakiyeHareketDto). İşaret bakiye farkından türetilir
  /// (HARCAMA / EL_KOYMA eksi, YUKLEME / IADE / KUPON / TELAFI_IADE artı).
  static CouponMovement movement(Map<String, dynamic> j) {
    final before = _n(j['oncekiBakiye']), after = _n(j['sonrakiBakiye']);
    final delta = after - before;
    final tutar = _n(j['tutar']);
    final signed = delta != 0 ? delta : (_negativeTypes.contains(j['tip']) ? -tutar : tutar);
    final desc = (j['aciklama'] as String?)?.trim() ?? '';
    return CouponMovement(
      id: _s(j['id']),
      title: desc.isNotEmpty ? desc : _s(j['tip']),
      date: _date(j['tarih']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      value: signed,
    );
  }

  static CouponKind kind(String? tip) => tip == 'YUZDE' ? CouponKind.percent : CouponKind.amount;

  static const _negativeTypes = {'HARCAMA', 'EL_KOYMA'};

  static String _s(Object? v) => v == null ? '' : v.toString();
  static num _n(Object? v) => v is num ? v : (v is String ? num.tryParse(v) ?? 0 : 0);
  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
}
