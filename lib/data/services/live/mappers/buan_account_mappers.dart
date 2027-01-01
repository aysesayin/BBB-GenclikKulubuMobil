import '../../../../core/utils/server_time.dart';
import '../../../models/buan/buan_league.dart';
import '../../../models/buan/point_movement.dart';
import 'content_mappers.dart';

/// Velinin çocuk ligi (`buan/lig/cocuklar`) ve Bursa Hesabı puan hareketleri (`puan-hareketlerim`) → modeller.
abstract final class BuanAccountMappers {
  static String _str(Object? v) => ContentMappers.str(v).trim();
  static String? _opt(Object? v) {
    final s = _str(v);
    return s.isEmpty ? null : s;
  }

  /// `CocukLigDurumu {cocukId, ad, hesapVar, yetiskin, katiliyor, ilceKodu}`.
  static BuanChildLeague childLeague(Map<String, dynamic> j) => BuanChildLeague(
    childId: _str(j['cocukId']),
    name: _str(j['ad']),
    hasAccount: j['hesapVar'] == true,
    adult: j['yetiskin'] == true,
    joined: j['katiliyor'] == true,
    districtId: _opt(j['ilceKodu']),
  );

  /// `PuanHareketiGorunumu.tip` (merkezin adları): bilinmeyen tür düzeltme sayılır.
  static PointMovementType movementType(Object? v) => switch (_str(v).toLowerCase()) {
    'kazanim' => PointMovementType.earn,
    'harcama' => PointMovementType.spend,
    'ters' => PointMovementType.refund,
    'expiry' => PointMovementType.expiry,
    _ => PointMovementType.other,
  };

  /// Merkezin puan kampanyası hareket kaynakları (`kaynak`; eski yanıtta yok).
  static const campaignSource = 'kampanya';
  static const campaignRevertSource = 'kampanya_iptal';

  /// `PuanHareketiGorunumu {id, tip, tutar (işaretli), durum, baslik, hediyeTalebiId, zaman, kaynak?, ebeveynKullandi?}`.
  static PointMovement movement(Map<String, dynamic> j) {
    final source = _str(j['kaynak']).toLowerCase();
    return PointMovement(
      id: _str(j['id']),
      type: source == campaignRevertSource ? PointMovementType.campaignReverted : movementType(j['tip']),
      amount: ContentMappers.int_(j['tutar']),
      title: _opt(j['baslik']),
      campaign: source == campaignSource || source == campaignRevertSource,
      parentUsed: j['ebeveynKullandi'] == true,
      at: parseAn(j['zaman']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
