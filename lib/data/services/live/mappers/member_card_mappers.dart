import '../../../../core/theme/card_palette.dart';
import '../../../../core/utils/server_time.dart';
import '../../../models/card/digital_card.dart';
import 'services_mappers.dart';

/// `GET profil` (VatandasDto) → kart yüzü; `POST kartim/kod` (KartKoduSonucu) → dönen kod.
/// Kartın kimlik satırı `kullaniciKodu`dur (profildeki kullanıcı kodu); claim gelmediyse boş → gizlenir.
abstract final class MemberCardMappers {
  /// Sunucu kod ömrünü bildirmezse (eski sürüm) kullanılan varsayılan.
  static const defaultLifetimeSeconds = 60;

  static DigitalCard card(Map<String, dynamic> profil) => DigitalCard(
    firstName: LiveJson.str(profil, 'ad'),
    lastName: LiveJson.str(profil, 'soyad'),
    memberNo: '',
    staff: isStaff(LiveJson.strings(profil, 'nitelikler')),
    userCode: LiveJson.str(profil, 'kullaniciKodu').trim(),
    maskedTckn: switch (LiveJson.str(profil, 'tcNoMaskeli')) {
      '' => null,
      final t => t,
    },
    birthDate: parseGun(profil['dogumTarihi']),
    memberSince: parseAn(profil['olusturmaTarihi']),
    status: switch (profil['durum']) {
      'AKTIF' => MemberStatus.active,
      'ASKIDA' => MemberStatus.suspended,
      'YASAKLI' => MemberStatus.banned,
      _ => MemberStatus.unknown,
    },
    phoneMasked: LiveJson.str(profil, 'telefonMaskeli'),
    emailMasked: LiveJson.str(profil, 'epostaMaskeli'),
    cardColor: CardColor.fromCode(profil['kartRengi']),
  );

  /// Bursa Hesabı'nın personel niteliği: `personel` ya da `personel:{kurum}` (site `personelMi`). Yakın niteliği
  /// (`personel_yakini:*`) personel sayılmaz.
  static bool isStaff(Iterable<String> codes) => codes.any((c) => c == 'personel' || c.startsWith('personel:'));

  /// Kod ömrünün yarısında yenilenir: okutulan kodun en az yarı ömrü kalır (cihaz saati kullanılmaz; ömür sunucu
  /// saatinden hesaplanır).
  static CardToken token(Map<String, dynamic> j) {
    final bitis = parseAn(j['gecerlilik']);
    final sunucu = parseAn(j['sunucuZamani']);
    final omur = bitis != null && sunucu != null ? bitis.difference(sunucu).inSeconds : defaultLifetimeSeconds;
    return CardToken(token: LiveJson.str(j, 'kod'), pin: LiveJson.str(j, 'kisaKod'), ttlSeconds: (omur ~/ 2).clamp(10, 60));
  }
}
