import '../../../models/buan/buan_celebration.dart';
import '../../../models/buan/buan_task.dart';
import '../../../models/buan/buan_transaction.dart';
import '../../../models/buan_tasks/daily_spin.dart';
import '../../../models/home/app_link.dart';
import '../../../models/home/home_items.dart';
import 'content_mappers.dart';
import 'opportunity_mappers.dart';

/// Canlı BU'AN modülü DTO'ları (`BuanGorevGorunumu`, `GorevTamamlamaSonucu`, `GorevlerimSatiri`, `PuanlarimSonucu`)
/// → mobil modeller. Bu sistem bakiye tutmaz: puan Bursa Hesabı cüzdanına yazılır. Vatandaşın tamamladığı türler
/// `BEYAN` (vatandaş "yaptım" der, gerekirse metinle) ve `SANS` (günlük şans çarkı; tutar sunucuda seçilir); diğerleri
/// olayla tamamlanır (`otomatik`).
abstract final class BuanMappers {
  /// `GET buan/kutlamalar` → {ogeler[], toplamPuan, sonAn, seri: {gun, hedef}?}.
  static BuanCelebration celebration(Map<String, dynamic> j) {
    int? n(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    String? s(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
    final seri = j['seri'];
    return BuanCelebration(
      items: [
        for (final o in (j['ogeler'] as List?) ?? const <Object?>[])
          if (o is Map)
            BuanCelebrationItem(
              type: switch (o['tur']) {
                'PUAN' => BuanCelebrationType.points,
                'SERI' => BuanCelebrationType.streak,
                'SEVIYE' => BuanCelebrationType.level,
                'ROZET' => BuanCelebrationType.badge,
                'LIG' => BuanCelebrationType.league,
                _ => BuanCelebrationType.unknown,
              },
              title: s(o['baslik']) ?? '',
              amount: n(o['tutar']) ?? 0,
              at: DateTime.tryParse(s(o['an']) ?? ''),
              taskType: s(o['gorevTuru']),
              icon: s(o['ikon']),
              levelRank: n(o['seviyeSira']),
              leagueMove: s(o['ligHareketi']),
              leagueRank: n(o['ligSirasi']),
              streakDays: n(o['seriGun']),
            ),
      ],
      total: n(j['toplamPuan']) ?? 0,
      lastAt: s(j['sonAn']),
      streak: seri is Map && n(seri['gun']) != null ? BuanCelebrationStreak(days: n(seri['gun'])!, target: n(seri['hedef'])) : null,
    );
  }

  static String _str(Object? v) => ContentMappers.str(v).trim();
  static String? _opt(Object? v) {
    final s = _str(v);
    return s.isEmpty ? null : s;
  }

  static int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
  static DateTime? _time(Object? v) => _opt(v) == null ? null : DateTime.tryParse(_str(v));
  static List<String> _lines(Object? v) => [
    for (final s in (v as List?) ?? const <Object?>[])
      if (_str(s).isNotEmpty) _str(s),
  ];

  static const spinType = 'SANS';
  static const declareType = 'BEYAN';

  /// `GorevTuru` → mobil tür; bilinmeyen (sonradan eklenen) tür genel detaya düşer.
  static const _types = <String, BuanTaskType>{
    spinType: BuanTaskType.spin,
    declareType: BuanTaskType.declare,
    'ANKET': BuanTaskType.survey,
    'TESIS_GELIS': BuanTaskType.qr,
    'ETKINLIK_KATILIM': BuanTaskType.attend,
    'DAVET': BuanTaskType.invite,
    'ADIM': BuanTaskType.steps,
    'UYGULAMA_GIRIS': BuanTaskType.appLogin,
  };

  static bool isSpin(Map<String, dynamic> j) => _str(j['tur']).toUpperCase() == spinType;

  /// Gruplar sitedeki sırayla; başlık ve not tasarımdaki metinler. Bilinmeyen grup kampanyalara düşer.
  static const _groups = <String, (String id, String title, String note)>{
    'GUNLUK': ('daily', 'Günlük', 'Gece 00:00’da yenilenir'),
    'HAFTALIK': ('weekly', 'Haftalık', 'Pazartesi yenilenir'),
    'TEK_SEFERLIK': ('once', 'Tek Seferlik', ''),
    'KAMPANYA': ('campaign', 'Özel Kampanyalar', ''),
  };

  static String _groupOf(Map<String, dynamic> j) {
    final g = _str(j['grup']).toUpperCase();
    return _groups.containsKey(g) ? g : 'KAMPANYA';
  }

  static List<Map<String, dynamic>> rows(Object? data) => [
    for (final j in (data as List?) ?? const <Object?>[])
      if (j is Map) j.cast<String, dynamic>(),
  ];

  /// `GET buan/gorevler` → bölümler (boş bölüm yok).
  static List<BuanTaskGroup> groups(Object? data) {
    final all = rows(data);
    return [
      for (final MapEntry(key: code, value: (id, title, note)) in _groups.entries)
        if (all.where((j) => _groupOf(j) == code).toList() case final list when list.isNotEmpty)
          BuanTaskGroup(id: id, title: title, note: note, tasks: [for (final j in list) task(j)]),
    ];
  }

  /// "Günde 1", "3 günde 1", "Haftada 2", "2 haftada 1", "Ayda 4", "1 kez" (tasarımdaki biçim).
  static String? frequency(Object? kind, int n) => switch (_str(kind).toUpperCase()) {
    'N_GUNDE_BIR' => n <= 1 ? 'Günde 1' : '$n günde 1',
    'HAFTADA_N' => 'Haftada $n',
    'N_HAFTADA_BIR' => n <= 1 ? 'Haftada 1' : '$n haftada 1',
    'AYDA_N' => 'Ayda $n',
    'BIR_KEZ' => '1 kez',
    _ => null,
  };

  /// Tavan yalnız pozitifse anlamlı (0 ya da boş = tavan yok).
  static int? _cap(Object? v) => switch (_int(v)) {
    final n? when n > 0 => n,
    _ => null,
  };

  /// Kişi durumu (oturumsuz istekte yok → yapılabilir). Dönem hakkı dolduysa `sonrakiZaman`a dek kilitli; bir kezlik
  /// görev tamamlandıysa bitti.
  static BuanTask task(Map<String, dynamic> j) {
    final kind = _str(j['tur']).toUpperCase();
    final next = _time(j['sonrakiZaman']);
    final (status, lock) = switch (_str(j['kisiDurumu']).toUpperCase()) {
      'ONAY_BEKLIYOR' => (BuanTaskStatus.pending, BuanTaskLock.none),
      'UYGUN_DEGIL' => (BuanTaskStatus.locked, BuanTaskLock.age),
      'TAMAMLANDI' when next != null => (BuanTaskStatus.locked, BuanTaskLock.limit),
      'TAMAMLANDI' => (BuanTaskStatus.done, BuanTaskLock.none),
      _ => (BuanTaskStatus.available, BuanTaskLock.none),
    };
    final quota = _int(j['donemHakki']) ?? 1;
    final used = _int(j['donemdeTamamlanan']);
    final code = _str(j['kod']);
    final link = _opt(j['baglanti']);
    return BuanTask(
      id: code,
      type: _types[kind] ?? BuanTaskType.unknown,
      title: _str(j['ad']),
      subtitle: _str(j['altBaslik']),
      points: _int(j['tutar']) ?? 0,
      pointsMax: _int(j['tutarUst']),
      status: status,
      lock: lock,
      availableAt: lock == BuanTaskLock.limit ? next : null,
      minAge: _int(j['minYas']),
      maxAge: _int(j['maxYas']),
      // "Haftada 2" gibi çok haklı görevlerde dönem ilerlemesi.
      progress: quota > 1 && used != null ? (used / quota).clamp(0, 1).toDouble() : null,
      tile: ContentMappers.toneIndex(code),
      frequency: frequency(j['siklikTuru'], _int(j['siklikDegeri']) ?? 1),
      rules: _lines(j['kurallar']),
      steps: _lines(j['adimlar']),
      requiresText: j['metinGerekir'] == true,
      link: link != null && link.startsWith('https://') ? link : null,
      needsApproval: j['onayGerekir'] != false,
      automatic: j['otomatik'] == true,
      imageUrl: OpportunityMappers.mediaUrl(j['gorselUrl']),
      dailyCap: _cap(j['gunlukTavan']),
      weeklyCap: _cap(j['haftalikTavan']),
      monthlyCap: _cap(j['aylikTavan']),
      stepGoal: _cap(j['adimEsigi']),
    );
  }

  /// `TamamlamaDurumu` → geçmiş satırı durumu.
  static BuanTxStatus txStatus(Object? v) => switch (_str(v).toUpperCase()) {
    'ONAY_BEKLIYOR' => BuanTxStatus.pending,
    'REDDEDILDI' => BuanTxStatus.rejected,
    'YAZILACAK' => BuanTxStatus.queued,
    'YAZILAMADI' => BuanTxStatus.failed,
    _ => BuanTxStatus.done,
  };

  /// `GorevTamamlamaSonucu`: puan yüklendiyse (ya da kısa süre içinde yüklenecekse) görev biter; beyan panel onayı
  /// bekler. Merkezin reddettiği (`YAZILAMADI`) kayıt panelden yeniden denenir → bekliyor.
  static TaskCompleteResult completeResult(Map<String, dynamic> j) {
    final s = txStatus(j['durum']);
    final earned = s == BuanTxStatus.done || s == BuanTxStatus.queued;
    return TaskCompleteResult(
      status: earned ? BuanTaskStatus.done : BuanTaskStatus.pending,
      awarded: earned ? _int(j['tutar']) : null,
    );
  }

  /// `GorevlerimSatiri` → geçmiş satırı (bu sistemde harcama yok; hepsi kazanç).
  static BuanTransaction transaction(Map<String, dynamic> j) => BuanTransaction(
    id: _str(j['id']),
    title: _str(j['gorevAdi']),
    amount: _int(j['tutar']) ?? 0,
    createdAt: _time(j['tarih']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    status: txStatus(j['durum']),
    note: _opt(j['retGerekcesi']),
  );

  /// `PuanlarimSonucu` → Puanlarım sayfası. Satırlar BU'AN görevi ya da program tamamlama; `cocukId` dolu satır
  /// çocuğun hesabına yazılır (toplama girmez). Sonraki sayfa `sayfa × boyut < toplamKayit` ise.
  static PointsPage points(Map<String, dynamic> j) {
    final page = _int(j['sayfa']) ?? 1, size = _int(j['boyut']) ?? 0, total = _int(j['toplamKayit']) ?? 0;
    return PointsPage(
      items: [for (final r in rows(j['kayitlar'])) pointEntry(r)],
      earned: _int(j['kazanilanToplam']) ?? 0,
      pending: _int(j['bekleyenToplam']) ?? 0,
      nextPage: size > 0 && page * size < total ? page + 1 : null,
    );
  }

  static BuanTransaction pointEntry(Map<String, dynamic> j) => BuanTransaction(
    id: _str(j['id']),
    title: _str(j['aciklama']),
    amount: _int(j['tutar']) ?? 0,
    createdAt: _time(j['tarih']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    status: txStatus(j['durum']),
    source: _str(j['kaynak']).toUpperCase() == 'PROGRAM' ? BuanTxSource.program : BuanTxSource.buan,
    forChild: _opt(j['cocukId']) != null,
  );

  /// Şans görevi → çark durumu. Dilim kimliği sırasıdır (sonuçtaki `dilimSirasi` 0 tabanlı).
  static DailySpinStatus spinStatus(Map<String, dynamic> j) => DailySpinStatus(
    available: task(j).status == BuanTaskStatus.available,
    slices: [
      for (final (i, v) in ((j['sansDilimleri'] as List?) ?? const <Object?>[]).indexed) SpinSlice(id: '$i', amount: _int(v) ?? 0),
    ],
    nextSpinAt: _time(j['sonrakiZaman']),
  );

  static SpinResult spinResult(Map<String, dynamic> j) =>
      SpinResult(sliceIndex: _int(j['dilimSirasi']) ?? 0, amount: _int(j['tutar']) ?? 0, nextSpinAt: _time(j['sonrakiZaman']));

  /// Keşfet "Bugünün Görevleri" kartı.
  static HomeTask homeTask(BuanTask t) {
    final spin = t.type == BuanTaskType.spin;
    return HomeTask(
      id: t.id,
      title: t.title,
      subtitle: t.subtitle.isNotEmpty ? t.subtitle : (t.frequency ?? ''),
      points: t.points,
      progress: t.progress ?? 0,
      icon: spin ? 'gift' : 'sparkle',
      accent: spin ? 'purple' : 'teal',
      link: spin ? const AppLink(type: 'dailySpin') : AppLink(type: 'task', id: t.id),
    );
  }
}
