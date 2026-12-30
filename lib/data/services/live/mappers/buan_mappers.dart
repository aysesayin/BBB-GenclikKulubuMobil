import 'dart:math' as math;

import '../../../models/buan/buan_badge.dart';
import '../../../models/buan/buan_celebration.dart';
import '../../../models/buan/buan_league.dart';
import '../../../models/buan/buan_task.dart';
import '../../../models/buan/buan_transaction.dart';
import '../../../models/buan/buan_wallet.dart';
import '../../../models/buan_tasks/daily_spin.dart';
import '../../../models/buan_tasks/photo_report.dart';
import '../../../models/buan_tasks/quiz.dart';
import '../../../models/games/game.dart';
import '../../../models/home/app_link.dart';
import '../../../models/home/home_feed.dart';
import '../../../models/home/home_items.dart';
import '../../../models/profile/profile_stats.dart';
import 'content_mappers.dart';
import 'opportunity_mappers.dart';
import 'profile_mappers.dart';
import 'survey_mappers.dart';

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
    watchType: BuanTaskType.watch,
    // Kullanıcı adıyla beyan (`metinGerekir`), panel onayı zorunlu: genel beyan akışı.
    'SOSYAL_TAKIP': BuanTaskType.declare,
    // Kazan görevleri (sözleşme §6.3): sunucuda doğrulanan bilgi yarışması (`YARISMA`), panel onaylı fotoğraf ve
    // fikir bildirimi (`BEYAN`, onay zorunlu).
    quizType: BuanTaskType.quiz,
    'FOTOGRAF': BuanTaskType.photo,
    'FIKIR': BuanTaskType.idea,
    gameType: BuanTaskType.games,
  };

  /// Oyun puanı görev türü (`GorevTuru.OYUN`): her oyunun kendi görevi var, listede tek satırda ([_games]).
  static const gameType = 'OYUN';

  /// Bilgi yarışması görev türü (`GorevTuru.BILGI_YARISMASI`). Quiz varlığı yalnız bu türle belirlenir: canlıdaki
  /// "Cevapla Kazan" adlı `ANKET` görevi anket kalır.
  static const quizType = 'BILGI_YARISMASI';

  static bool isSpin(Map<String, dynamic> j) => _str(j['tur']).toUpperCase() == spinType;

  static bool isQuiz(Map<String, dynamic> j) => _str(j['tur']).toUpperCase() == quizType;

  /// Yalnız sitede yapılan görev (`yuzey: WEB`, ör. `WEB_GIRIS`) uygulamada listelenmez.
  static bool _inApp(Map<String, dynamic> j) =>
      _str(j['yuzey']).toUpperCase() != 'WEB' && _str(j['tur']).toUpperCase() != 'WEB_GIRIS';

  /// Olayla (`OLAY`) tamamlanan görev: "Otomatik" rozeti, "Yaptım" yok. Rozet sunucunun `otomatik` alanından değil
  /// tamamlama biçiminden kurulur (sözleşme §6.2): izleme (`IZLEME`) ve yarışma (`YARISMA`) sunucuda `otomatik: true`
  /// gelir (`tamamla` ucu kabul etmez) ama kullanıcı kendisi yapar: "Yapılabilir", kendi ekranına açılır. Biçim
  /// gelmezse (eski yanıt) `otomatik` alanı geçerlidir.
  static bool _automatic(Map<String, dynamic> j) {
    final mode = _str(j['tamamlamaBicimi']).toUpperCase();
    if (mode.isNotEmpty) return mode == 'OLAY';
    return j['otomatik'] == true;
  }

  /// İzle kazan görevi yalnız oynatılabilirse (YouTube kimliği ve süresi var) listelenir; diğer türler etkilenmez.
  static bool _playable(Map<String, dynamic> j) {
    if (_str(j['tur']).toUpperCase() != watchType) return true;
    final d = _kindData(j);
    return _str(d['videoKimligi']).isNotEmpty && (_int(d['sureSaniye']) ?? 0) > 0;
  }

  /// İzle kazan görev türü (`GorevTuru.VIDEO_IZLE`).
  static const watchType = 'VIDEO_IZLE';

  /// `turVerisi` (türe özgü vatandaş verisi; yoksa boş).
  static Map<String, dynamic> _kindData(Map<String, dynamic> j) =>
      j['turVerisi'] is Map ? (j['turVerisi'] as Map).cast<String, dynamic>() : const <String, dynamic>{};

  /// ADIM eşiği: `adimEsigi`, yoksa `turVerisi.esik`.
  static int? _stepGoal(Map<String, dynamic> j) =>
      _cap(j['adimEsigi']) ?? (j['turVerisi'] is Map ? _cap((j['turVerisi'] as Map)['esik']) : null);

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

  static bool _isGame(Map<String, dynamic> j) => _str(j['tur']).toUpperCase() == gameType;

  /// `GET buan/gorevler` → bölümler (boş bölüm yok). Oyun görevleri tek satırdır ([_games]): 13 ayrı kart listeyi
  /// doldurmasın. Satır, ilk oyunun bölümünde ve yerinde durur.
  static List<BuanTaskGroup> groups(Object? data) {
    final all = rows(data).where((j) => _inApp(j) && _playable(j) && !GameIds.retiredTasks.contains(_str(j['kod']))).toList();
    final games = all.where(_isGame).toList();
    return [
      for (final MapEntry(key: code, value: (id, title, note)) in _groups.entries)
        if ([
              for (final j in all)
                if (_groupOf(j) == code && (!_isGame(j) || identical(j, games.first))) _isGame(j) ? _games(games) : task(j),
            ]
            case final list when list.isNotEmpty)
          BuanTaskGroup(id: id, title: title, note: note, tasks: list),
    ];
  }

  /// Bütün oyun görevleri tek kartta: "Oyna Kazan". Ödül "+5–65": bir oyunun puanı ile bugün hâlâ alınabilecek toplam.
  /// İlerleme puanı alınan oyunların oranı; hepsi alınınca kart yarına kadar kilitli. Metinleri ekran çevirir
  /// (`buanTaskTitle`).
  static BuanTask _games(List<Map<String, dynamic>> list) {
    final tasks = [for (final j in list) task(j)];
    final open = tasks.where((t) => t.status == BuanTaskStatus.available).toList();
    final earned = tasks.where((t) => t.isDone || t.lock == BuanTaskLock.limit).length;
    final shown = open.isEmpty ? tasks : open;
    final points = shown.map((t) => t.points).reduce(math.min);
    final next = [for (final t in tasks) ?t.availableAt]..sort();
    final first = shown.firstWhere((t) => t.lock == BuanTaskLock.limit, orElse: () => shown.first);
    return BuanTask(
      id: GameIds.allGamesTask,
      type: BuanTaskType.games,
      title: gamesTitle,
      subtitle: gamesSubtitle,
      points: points,
      pointsMax: shown.fold<int>(0, (sum, t) => sum + t.points),
      status: open.isEmpty ? first.status : BuanTaskStatus.available,
      lock: open.isEmpty ? first.lock : BuanTaskLock.none,
      availableAt: open.isEmpty && first.lock == BuanTaskLock.limit ? next.firstOrNull : null,
      minAge: open.isEmpty ? first.minAge : null,
      maxAge: open.isEmpty ? first.maxAge : null,
      progress: earned == 0 ? null : earned / tasks.length,
      tile: _typeTiles[BuanTaskType.games],
      needsApproval: false,
    );
  }

  static const gamesTitle = 'Oyna Kazan';
  static const gamesSubtitle = 'Her oyundan günde bir kez puan alırsın.';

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
    final type = _types[kind] ?? BuanTaskType.unknown;
    final title = _str(j['ad']);
    final data = _kindData(j);
    return BuanTask(
      id: code,
      type: type,
      title: title,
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
      tile: taskTile(type, code: code, title: title),
      frequency: frequency(j['siklikTuru'], _int(j['siklikDegeri']) ?? 1),
      rules: _lines(j['kurallar']),
      steps: _lines(j['adimlar']),
      requiresText: j['metinGerekir'] == true,
      link: link != null && link.startsWith('https://') ? link : null,
      // Şans çarkı onaysızdır (puan hemen yazılır); diğerlerinde panelin `onayGerekir` seçimi.
      needsApproval: kind != spinType && j['onayGerekir'] != false,
      automatic: _automatic(j),
      imageUrl: OpportunityMappers.mediaUrl(j['gorselUrl']),
      dailyCap: _cap(j['gunlukTavan']),
      weeklyCap: _cap(j['haftalikTavan']),
      monthlyCap: _cap(j['aylikTavan']),
      stepGoal: _stepGoal(j),
      periodQuota: _int(j['donemHakki']),
      periodUsed: used,
      quizQuestionCount: type == BuanTaskType.quiz ? _cap(data['soruSayisi']) : null,
      quizPassThreshold: type == BuanTaskType.quiz ? _cap(data['gecmeEsigi']) : null,
      quizQuestionSeconds: type == BuanTaskType.quiz ? _cap(data['soruSuresiSaniye']) : null,
      quizCategory: type == BuanTaskType.quiz ? _opt(data['kategori'])?.toUpperCase() : null,
      topics: type == BuanTaskType.idea || type == BuanTaskType.photo ? [for (final k in _lines(data['konular'])) k.toUpperCase()] : const [],
      photoTheme: type == BuanTaskType.photo ? _opt(data['tema'])?.toUpperCase() : null,
      surveyTemplateId: type == BuanTaskType.survey ? _opt(data['anketSablonuId']) : null,
    );
  }

  /// Görev karosunun rengi (1–6) tasarımdaki (mock `buan.tasks.json`) gibi türe göre: Bir Adım At 5 · İzle Kazan 3 ·
  /// Günlük Şans 6 · Cevapla Kazan 1 · Fikrin ile Kazan 6 · Davet Et 4 · Gönül Dostu 2 · BİKO 3 · Takip Et 1 · QR 4 ·
  /// Çek Kazan 2. Tasarımda olmayan türler en yakın tasarım görevinin rengini alır (anket → Cevapla, uygulama girişi →
  /// İzle, etkinliğe katılım → QR). Genel (beyan) görevde başlıktan çıkan görünüm sayılır ([homeLook]: "Adım At Kazan"
  /// adım yeşili); o da tutmazsa renk koddan.
  static int taskTile(BuanTaskType type, {required String code, required String title}) =>
      _typeTiles[type] ?? _lookTiles[_titleLook(ContentMappers.fold(title))?.$1] ?? ContentMappers.toneIndex(code);

  static const _typeTiles = <BuanTaskType, int>{
    BuanTaskType.steps: 5,
    BuanTaskType.watch: 3,
    BuanTaskType.spin: 6,
    BuanTaskType.quiz: 1,
    BuanTaskType.survey: 1,
    BuanTaskType.idea: 6,
    BuanTaskType.invite: 4,
    BuanTaskType.volunteer: 2,
    BuanTaskType.biko: 3,
    BuanTaskType.follow: 1,
    BuanTaskType.qr: 4,
    BuanTaskType.attend: 4,
    BuanTaskType.photo: 2,
    BuanTaskType.appLogin: 3,
    BuanTaskType.games: 6,
  };

  /// [homeLook] ikon anahtarı → karo rengi ([_typeTiles]'taki karşılık türün rengi).
  static const _lookTiles = <String, int>{
    'steps': 5,
    'play': 3,
    'question': 1,
    'poll': 1,
    'phone': 3,
    'invite': 4,
    'gift': 6,
    'heart': 2,
    'qr': 4,
    'camera': 2,
    'calendar': 4,
  };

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
    source: switch (_str(j['kaynak']).toUpperCase()) {
      'PROGRAM' => BuanTxSource.program,
      'BONUS' => BuanTxSource.bonus,
      _ => BuanTxSource.buan,
    },
    bonusKind: bonusKind(j['bonusTuru']),
    forChild: _opt(j['cocukId']) != null,
  );

  /// `bonusTuru` → [BuanBonusKind]; tanınmayan (sonradan eklenen) tür null ("Bonus").
  static BuanBonusKind? bonusKind(Object? v) => switch (_str(v).toUpperCase()) {
    'SERI' => BuanBonusKind.streak,
    'SEVIYE' => BuanBonusKind.level,
    'ROZET' => BuanBonusKind.badge,
    'LIG' => BuanBonusKind.league,
    'FIRSAT' => BuanBonusKind.opportunity,
    _ => null,
  };

  /// `GecmisSatiri` (`buan/gecmisim`) → geçmiş satırı: görev gönderimi (`BUAN`) ya da görev dışı bonus (`BONUS`).
  /// Bonusta ret gerekçesi yoktur (gelse de yazılmaz); bu uçta harcama yok, hepsi kazanç.
  static BuanTransaction historyEntry(Map<String, dynamic> j) {
    final bonus = _str(j['kaynak']).toUpperCase() == 'BONUS';
    return BuanTransaction(
      id: _str(j['id']),
      title: _str(j['ad']),
      amount: _int(j['tutar']) ?? 0,
      createdAt: _time(j['tarih']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      status: txStatus(j['durum']),
      note: bonus ? null : _opt(j['retGerekcesi']),
      source: bonus ? BuanTxSource.bonus : BuanTxSource.buan,
      bonusKind: bonus ? bonusKind(j['bonusTuru']) : null,
    );
  }

  /// `BuanOzetim` (`buan/ozetim`) → [BuanSummary]. Tanınmayan `cuzdan` değeri "şu an alınamadı" sayılır.
  static BuanSummary summary(Map<String, dynamic> j) => BuanSummary(
    spendable: _int(j['harcanabilir']),
    reserved: _int(j['rezerve']),
    totalEarned: _int(j['toplamKazanilan']) ?? 0,
    spent: _int(j['harcanan']),
    pendingApproval: _int(j['onayBekleyen']) ?? 0,
    wallet: switch (_str(j['cuzdan']).toUpperCase()) {
      'ACIK' => BuanWalletState.open,
      'KAPALI' => BuanWalletState.closed,
      'HESAP_BAGLI_DEGIL' => BuanWalletState.notLinked,
      _ => BuanWalletState.unavailable,
    },
  );

  /// `GET buan/seri` (web ve mobil girişe ortak giriş serisi) → [BuanStreak]. `gun` bugün girilmediyse dünle biten
  /// seridir; `hafta` pazartesi–pazar yedi gün. Bonus kapalıysa (`bonusGunu`/`bonusPuani` null ya da 0) bonus yok.
  static BuanStreak streak(Map<String, dynamic> j) {
    final bonusDay = _int(j['bonusGunu']), bonus = _int(j['bonusPuani']);
    final hasBonus = (bonusDay ?? 0) > 0 && (bonus ?? 0) > 0;
    return BuanStreak(
      days: _int(j['gun']) ?? 0,
      bonusDay: hasBonus ? bonusDay : null,
      bonusAmount: hasBonus ? bonus : null,
      week: [
        for (final d in rows(j['hafta']))
          if (_time(d['tarih']) case final date?) BuanStreakDay(date: date, done: d['girildi'] == true, today: d['bugun'] == true),
      ],
    );
  }

  /// `GET buan/seviye` → [BuanLevel]. Seviye adları ve eşikler panelden (BU'AN › Seviyeler).
  static BuanLevel level(Map<String, dynamic> j) => BuanLevel(
    level: _int(j['seviye']) ?? 1,
    name: _str(j['ad']),
    nextName: _opt(j['sonrakiAd']),
    pointsToNext: _int(j['sonrakineKalan']) ?? 0,
    progress: ((j['ilerleme'] as num?)?.toDouble() ?? 0).clamp(0, 1).toDouble(),
    tiers: [for (final t in rows(j['seviyeler'])) _str(t['ad'])],
  );

  /// Sitenin ikon kataloğu (`IkonKatalogu`) → [BuanIcons.byKey] anahtarı; karşılığı yoksa yıldız.
  static const _badgeIcons = <String, String>{
    'steps': 'step',
    'swim': 'waves',
    'wave': 'waves',
    'gamepad': 'game',
    'meal': 'lunch',
    'market': 'bag',
    'tent': 'campfire',
    'temple': 'museum',
    'user': 'users',
    'users': 'users',
    'mountain': 'mountain',
    'building': 'building',
    'cable': 'cable',
    'camera': 'camera',
    'book': 'book',
    'cap': 'cap',
    'heart': 'heart',
    'tag': 'tag',
    'star': 'star',
    'clipboard': 'clipboard',
    'calendar': 'calendar',
    'clock': 'clock',
    'pin': 'pin',
    'shield': 'shield',
    'tower': 'tower',
    'mic': 'mic',
    'compass': 'compass',
    'route': 'route',
    'globe': 'globe',
    'chat': 'chat',
    'ticket': 'ticket',
    'coin': 'coin',
    'ball': 'ball',
    'qr': 'qr',
  };

  static String badgeIcon(Object? v) => _badgeIcons[_str(v).toLowerCase()] ?? 'star';

  /// `GET buan/rozetler` satırı → [BuanBadge]. Kilitli rozetin koşul metni ekranda [BuanBadge.conditionKind]'dan
  /// kurulur; kutu rengi sıraya göre döner ([tileCount] renk).
  static BuanBadge badge(Map<String, dynamic> j, int index) => BuanBadge(
    id: _str(j['id']),
    title: _str(j['ad']),
    description: _str(j['aciklama']),
    earned: j['kazanildi'] == true,
    earnedAt: _time(j['kazanmaAni']),
    icon: badgeIcon(j['ikon']),
    tile: index % tileCount + 1,
    conditionKind: _opt(j['kosulTuru'])?.toUpperCase(),
    conditionTaskType: _opt(j['kosulKazanimTuru'])?.toUpperCase(),
    current: _int(j['mevcut']) ?? 0,
    target: _int(j['hedef']) ?? 0,
    bonus: _int(j['bonus']) ?? 0,
  );

  static const tileCount = 6;

  /// Profil "Rozet vitrinim" sticker'ı. İkon anahtarı Rozetler sayfasıyla aynı ([BuanIcons.byKey]).
  static FeaturedBadge featuredBadge(BuanBadge b) => FeaturedBadge(id: b.id, name: b.title, icon: b.icon, tone: b.tile);

  static List<BuanBadge> badges(Object? data) => [for (final (i, j) in rows(data).indexed) badge(j, i)];

  static const leagueScopes = {BuanLeagueScope.global: 'GENEL', BuanLeagueScope.district: 'ILCE'};

  static BuanLeagueEntry leagueEntry(Map<String, dynamic> j) => BuanLeagueEntry(
    rank: _int(j['sira']) ?? 0,
    // Vatandaş kimliği yanıtta yok (KVKK); satır sırayla ayırt edilir.
    userId: 'sira-${_int(j['sira']) ?? 0}',
    name: _str(j['ad']),
    initials: _str(j['basHarfler']),
    avatarUrl: ProfileMappers.avatarUrl(j['gorselAdresi']),
    points: _int(j['puan']) ?? 0,
    isMe: j['ben'] == true,
    zone: switch (_str(j['bolge']).toUpperCase()) {
      'YUKSELME' => BuanLeagueZone.promotion,
      'DUSME' => BuanLeagueZone.relegation,
      _ => null,
    },
  );

  /// `LigGorunumu` → [BuanLeague]. İlçe sıralaması kişinin kendi ilçesidir (gezilemez); bölgeler satırlardan. Sunucuda
  /// `kademe`/`ustKademe`/`altKademe` hep kişinin kendi kademesidir: başka kademe gösteriliyorsa (`gosterilenKademeSira`)
  /// ad, komşular ve sayılar merdivenden alınır.
  static BuanLeague league(Map<String, dynamic> j) {
    final tier = j['kademe'] is Map ? (j['kademe'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final tiers = [
      for (final t in rows(j['kademeler']))
        if (_int(t['sira']) case final order?)
          BuanLeagueTier(
            order: order,
            name: _str(t['ad']),
            promoteCount: _int(t['yukselmeSayisi']) ?? 0,
            relegateCount: _int(t['dusmeSayisi']) ?? 0,
            mine: t['benim'] == true,
          ),
    ];
    final own = _int(tier['sira']);
    final shown = _int(j['gosterilenKademeSira']) ?? own;
    final at = own == shown ? -1 : tiers.indexWhere((t) => t.order == shown);
    final watched = at < 0 ? null : tiers[at];
    final me = j['ben'] is Map ? leagueEntry((j['ben'] as Map).cast<String, dynamic>()) : null;
    return BuanLeague(
      scope: leagueScopes.entries.where((e) => e.value == _str(j['kapsam']).toUpperCase()).firstOrNull?.key ?? BuanLeagueScope.global,
      tierName: watched?.name ?? _str(tier['ad']),
      promoteTo: watched == null ? _opt(j['ustKademe']) : tiers.elementAtOrNull(at + 1)?.name,
      relegateTo: watched == null ? _opt(j['altKademe']) : (at > 0 ? tiers[at - 1].name : null),
      promoteCount: watched?.promoteCount ?? _int(tier['yukselmeSayisi']) ?? 0,
      relegateCount: watched?.relegateCount ?? _int(tier['dusmeSayisi']) ?? 0,
      seasonEndsAt: _time(j['haftaSonu'])?.toLocal() ?? DateTime.now(),
      entries: [for (final r in rows(j['siralama'])) leagueEntry(r)],
      me: me,
      pointsToPromotion: _int(j['yukselmeyeKalan']),
      districtId: _opt(j['ilceKodu']),
      districts: [for (final d in rows(j['ilceler'])) BuanDistrict(id: _str(d['kod']), name: _str(d['ad']))],
      enabled: j['etkin'] != false,
      join: switch (_str(j['katilim']).toUpperCase()) {
        'KATILIYOR' => BuanLeagueJoin.joined,
        'VELI_ONAYI_GEREKLI' => BuanLeagueJoin.parentRequired,
        'UYGUN_DEGIL' => BuanLeagueJoin.ineligible,
        _ => BuanLeagueJoin.notJoined,
      },
      districtChangeAt: _time(j['ilceDegisebilirAni'])?.toLocal(),
      districtBrowsable: false,
      serverZones: true,
      tiers: tiers,
      ownTier: own,
      shownTier: watched?.order ?? own,
    );
  }

  /// Keşfet lig kartı: yalnız lige katılan ve sıralamada yeri olan kişi için (yoksa null → kart çizilmez). İlerleme
  /// yükselme bölgesine: puan / (puan + kalan); bölgedeyse ya da en üstteyse dolu.
  static HomeLeague? homeLeague(BuanLeague l, {required DateTime now}) {
    final me = l.me;
    if (!l.enabled || l.join != BuanLeagueJoin.joined || me == null) return null;
    final left = l.pointsToPromotion;
    final top = left == null || l.promoteTo == null;
    return HomeLeague(
      tier: l.tierName,
      rank: me.rank,
      secondsLeft: l.seasonEndsAt.difference(now).inSeconds.clamp(0, 1 << 31),
      pointsToPromotion: left ?? 0,
      progress: top || left <= 0 || me.points + left <= 0 ? 1 : me.points / (me.points + left),
      topTier: top,
    );
  }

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

  /// Bilgi yarışmasının varsayılan soru süresi (koşul alanı `soruSuresiSaniye`, sözleşme §6.3).
  static const defaultQuizSeconds = 20;

  /// Açılamayan bilgi yarışması (dönem hakkı doldu, yaş uygun değil, bir kezlik görev bitti) → sorusuz [Quiz]: ekran
  /// nedeni ve yeni hakkın açılacağı anı gösterir. [lock] / [availableAt] verilmezse görevin kişi durumundan.
  static Quiz quizClosed(BuanTask t, {BuanTaskLock? lock, DateTime? availableAt}) => Quiz(
    id: t.id,
    title: t.title,
    reward: t.points,
    timeLimitSec: t.quizQuestionSeconds ?? defaultQuizSeconds,
    weeklyLimit: t.periodQuota ?? 1,
    remainingThisWeek: 0,
    availableAgainAt: availableAt ?? t.availableAt,
    passThreshold: t.quizPassThreshold,
    lock: lock ?? (t.lock == BuanTaskLock.none ? BuanTaskLock.limit : t.lock),
  );

  /// `POST buan/gorevler/{kod}/yarisma` yanıtı + görev → oynanacak [Quiz]. Doğru şık yanıtta yoktur. Şık kimliği
  /// oturumdaki sıradır (`"0"`–`"3"`): cevaptaki `secenek` ve sonuçtaki `dogruSecenek` bu sıradır. Kalan hak görevin
  /// dönem verisinden (`donemHakki − donemdeTamamlanan`).
  static Quiz quiz(BuanTask t, Map<String, dynamic> j) {
    final seconds = _cap(j['soruSuresiSaniye']) ?? t.quizQuestionSeconds ?? defaultQuizSeconds;
    return Quiz(
      id: t.id,
      title: t.title,
      reward: t.points,
      timeLimitSec: seconds,
      questions: [
        for (final q in rows(j['sorular']))
          if (_opt(q['id']) case final id?)
            QuizQuestion(
              id: id,
              text: _str(q['soru']),
              options: [for (final (i, s) in ((q['secenekler'] as List?) ?? const <Object?>[]).indexed) QuizOption(id: '$i', label: _str(s))],
            ),
      ],
      weeklyLimit: t.periodQuota ?? 1,
      remainingThisWeek: t.remainingInPeriod,
      maxAnswerSec: _cap(j['azamiCevapSaniye']) ?? seconds * 2 + 2,
      readingAllowanceSec: switch (_int(j['okumaPayiSaniye'])) {
        final n? when n >= 0 => n,
        _ => null,
      },
      passThreshold: _cap(j['gecmeEsigi']) ?? t.quizPassThreshold,
      validUntil: _time(j['sonGecerlilikAni']),
    );
  }

  /// `POST …/yarisma/cevap` → [QuizAnswerResult]. `dogruSecenek` oturum sırasıdır; bu uçta puan verilmez.
  static QuizAnswerResult quizAnswer(Map<String, dynamic> j) => QuizAnswerResult(
    correctOptionId: '${_int(j['dogruSecenek']) ?? ''}',
    correct: j['dogru'] is bool ? j['dogru'] as bool : null,
    explanation: _opt(j['aciklama']),
    timedOut: j['sureAsildi'] == true,
  );

  /// `YarismaTamamlamaSonucu` → [QuizResult]. Geçemeyen denemede `tamamlama` null: puan yazılmaz, hak tüketilmez.
  /// Geçtiyse `YAZILDI` / `YAZILACAK` kazanılmış sayılır; `YAZILAMADI` kazanım kayıtlı ama puan bekliyor.
  static QuizResult quizResult(Map<String, dynamic> j) {
    final c = j['tamamlama'] is Map ? (j['tamamlama'] as Map).cast<String, dynamic>() : null;
    final done = c == null ? null : completeResult(c);
    return QuizResult(
      correct: _int(j['dogruSayisi']),
      total: _int(j['toplam']),
      passThreshold: _int(j['gecmeEsigi']),
      passed: j['gecti'] is bool ? j['gecti'] as bool : (c != null ? true : null),
      awarded: done != null && done.status == BuanTaskStatus.done ? done.awarded ?? 0 : 0,
      pending: done != null && done.status != BuanTaskStatus.done,
      nextAvailableAt: c == null ? null : _time(c['sonrakiZaman']),
    );
  }

  /// Fotoğraf (`FOTOGRAF`) ve fikir (`FIKIR`) görevlerinin not / fikir metni sınırları (sözleşme §6.3).
  static const photoTextMin = 10, photoTextMax = 500, ideaTextMin = 20, ideaTextMax = 1000;

  /// `FIKIR` / `FOTOGRAF` görevi → Çek Kazan sekmesi: kimlik görev kodu, etiket ad, ödül tutar, konular
  /// `turVerisi.konular` (etiketi ekranda yerelleşir), tema `turVerisi.tema`, kişi durumu ve kilit görevden.
  static PhotoReportType reportType(BuanTask t) {
    final photo = t.type == BuanTaskType.photo;
    return PhotoReportType(
      id: t.id,
      label: t.title,
      reward: t.points,
      requiresPhoto: photo,
      categories: [for (final k in t.topics) ReportCategory(id: k)],
      theme: t.photoTheme,
      minTextLength: photo ? photoTextMin : ideaTextMin,
      maxTextLength: photo ? photoTextMax : ideaTextMax,
      status: t.status,
      lock: t.lock,
      availableAt: t.availableAt,
      minAge: t.minAge,
      maxAge: t.maxAge,
    );
  }

  /// `GorevlerimSatiri` (`tur` FIKIR / FOTOGRAF) → Gönderilerim satırı. Onaylanan (`YAZILACAK`, `YAZILDI`, merkezin
  /// reddettiği `YAZILAMADI`) onaylandı sayılır; ret gerekçesi satırın notudur. `belgeId` yalnız fotoğrafta (saklama
  /// süresi dolup silindiyse null).
  static PhotoReport photoReport(Map<String, dynamic> j) {
    final photo = _str(j['tur']).toUpperCase() == 'FOTOGRAF';
    final status = switch (_str(j['durum']).toUpperCase()) {
      'ONAY_BEKLIYOR' => ReportStatus.pending,
      'REDDEDILDI' => ReportStatus.rejected,
      _ => ReportStatus.approved,
    };
    return PhotoReport(
      id: _str(j['id']),
      title: _str(j['gorevAdi']),
      createdAt: _time(j['tarih']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      status: status,
      statusNote: status == ReportStatus.rejected ? _opt(j['retGerekcesi']) : null,
      reward: _int(j['tutar']) ?? 0,
      documentId: photo ? _opt(j['belgeId']) : null,
      topic: _opt(j['konu'])?.toUpperCase(),
      photo: photo,
    );
  }

  /// Beyan görevinin başlığı mobilde izlenen bir işi mi anlatıyor: adım (Sağlık verisi → `buan/adim`), uygulama
  /// girişi (`buan/uygulama-girisi`), anket (yanıtlanınca). Bunlar "Yaptım, bildir" ile tamamlanmaz. Tek sözcük
  /// yetmez, işi açıkça anlatan ifade gerekir: "Adım At Kazan", "5.000 adım", "10 bin adım", "adım sayar",
  /// "Uygulama(ya) giriş yap", "Uygulamayı aç", "Ankete katıl", "Anketi doldur". "Kariyerde ilk adım: CV atölyesi",
  /// "Adım Adım Bursa gezisi", "Kütüphaneye giriş yap" gerçek beyan görevidir, listelenir. Başlık [ContentMappers.fold]
  /// ile küçültülmüş gelir; Türkçe karaktersiz yazım da ("adim", "katil") tutar.
  static final _trackedTitle = RegExp(
    r'(?<![\p{L}\p{N}])(?:'
    r'ad[ıi]m\s+at(?:[ıi]n|arak)?(?![\p{L}\p{N}])'
    r'|ad[ıi]m\s+say(?:ar|ac[ıi]|[ıi]s[ıi]|[ıi]n[ıi]?)?(?![\p{L}\p{N}])'
    r'|ad[ıi]m\s+hedef'
    r'|(?:\d{1,3}(?:[.,]\d{3})+|\d{3,}|\d+\s*bin)\s*ad[ıi]m'
    r'|uygulama(?:ya)?\s+gir'
    r'|uygulamay[ıi]\s+a[çc](?:arak|[ıi]n)?(?![\p{L}\p{N}])'
    r'|anket(?:e|i|ini|imize|imizi)?\s+(?:kat[ıi]l|doldur|yan[ıi]tla|cevapla)'
    r')',
    unicode: true,
  );

  /// Görev uygulamada listelenir mi? [mobile]: mobil BU'AN açık (`buan/mobil-durumu` `etkin`).
  /// - Başlığı izlenen bir işi anlatan beyan görevi ("Adım At Kazan" türü `BEYAN`, [_trackedTitle]) listelenmez: adımı
  ///   kişi beyan etmez, cihaz sayar. Kurum görevi kendi türüyle (`ADIM`, `UYGULAMA_GIRIS`, `ANKET`) açınca görünür.
  /// - Adım ve uygulama girişi görevleri yalnız mobil BU'AN açıkken; adım görevi eşiği (`adimEsigi` / `turVerisi.esik`)
  ///   varsa.
  /// Oyun puanı görevi (`oyun-` kodlu beyan) oyunla tamamlandığından her zaman listelenir.
  static bool listable(BuanTask t, {required bool mobile}) => switch (t.type) {
    BuanTaskType.steps => mobile && t.stepGoal != null,
    BuanTaskType.appLogin => mobile,
    // İzle kazan (`izleme` → `izleme/tamamla`) kendi ekranında oynatılır (oynatılamayan video görevi [groups]'ta düşer).
    BuanTaskType.watch => true,
    BuanTaskType.declare => t.id.toLowerCase().startsWith('oyun-') || !_trackedTitle.hasMatch(ContentMappers.fold(t.title)),
    _ => true,
  };

  /// [listable] görevlerle bölümler (boşalan bölüm düşer).
  static List<BuanTaskGroup> listableGroups(List<BuanTaskGroup> groups, {required bool mobile}) => [
    for (final g in groups)
      if (g.tasks.where((t) => listable(t, mobile: mobile)).toList() case final list when list.isNotEmpty) g.copyWith(tasks: list),
  ];

  /// Keşfet "Bugünün Görevleri" kartı; ikon ve halka rengi [homeLook]. Şans çarkı ve adım görevi kendi ekranına açılır.
  static HomeTask homeTask(BuanTask t) {
    final (icon, accent) = homeLook(t);
    return HomeTask(
      id: t.id,
      title: t.title,
      subtitle: t.subtitle.isNotEmpty ? t.subtitle : (t.frequency ?? ''),
      points: t.points,
      progress: t.progress ?? 0,
      icon: icon,
      accent: accent,
      link: switch (t.type) {
        BuanTaskType.spin => const AppLink(type: 'dailySpin'),
        BuanTaskType.steps => const AppLink(type: 'steps'),
        BuanTaskType.games => const AppLink(type: 'games'),
        // Video görevi oynatıcıda, kendi koduyla (birden çok izleme görevi olabilir).
        BuanTaskType.watch => AppLink(type: 'watchEarn', id: t.id),
        // Bilgi yarışması kendi ekranında, görev koduyla (`?gorev=`); kilitli ya da biten görev de oraya açılır, ekran
        // kalan hakkı ve yeni hakkın açılacağı anı söyler.
        BuanTaskType.quiz => AppLink(type: 'quiz', id: t.id),
        // Fotoğraf görevi Çek Kazan ekranında (görev kodu → `?gorev=` sekmesi). Fikir görevi detaydan "Fikrini gönder" ile
        // kendi sekmesine açılır (`photoReport` bağlantısı kimliği henüz yok sayıyor; Fikir sekmesi seçilmezdi).
        BuanTaskType.photo => AppLink(type: 'photoReport', id: t.id),
        // Şablona bağlı anket görevi doğrudan o genel anketin formuna; koşulsuz anket görevi detaya (anket listesi).
        BuanTaskType.survey when t.surveyTemplateId != null => AppLink(type: 'survey', id: '${SurveyMappers.generalPrefix}${t.surveyTemplateId}'),
        _ => AppLink(type: 'task', id: t.id),
      },
    );
  }

  /// Görev kartının ikonu (`HomeIcons.of` anahtarı) ve halka rengi; tasarımdaki gibi: Bir Adım At yeşil adım ·
  /// İzle Kazan turkuaz oynat · Cevapla Kazan pembe soru. Kurum çoğu görevi genel beyan (`BEYAN`) olarak açıyor
  /// ("Adım At Kazan", "Ankete katılarak puan kazanma"); türü genel olan görevin türü başlığından çıkarılır.
  /// Oyun puanı görevleri (`oyun-` kodlu beyan: oyun-bursa-bilgi, oyun-hafiza …) oyun ikonuyla. Hiçbiri tutmazsa ✦
  /// turkuaz.
  static (String icon, String accent) homeLook(BuanTask t) =>
      _typeLooks[t.type] ??
      (t.id.toLowerCase().startsWith('oyun-') ? ('game', 'yellow') : null) ??
      _titleLook(ContentMappers.fold(t.title)) ??
      ('sparkle', 'teal');

  static const _typeLooks = <BuanTaskType, (String, String)>{
    BuanTaskType.steps: ('steps', 'green'),
    BuanTaskType.watch: ('play', 'teal'),
    BuanTaskType.quiz: ('question', 'pink'),
    BuanTaskType.survey: ('poll', 'pink'),
    BuanTaskType.spin: ('gift', 'purple'),
    BuanTaskType.appLogin: ('phone', 'teal'),
    BuanTaskType.qr: ('qr', 'purple'),
    BuanTaskType.attend: ('calendar', 'yellow'),
    BuanTaskType.invite: ('invite', 'yellow'),
    BuanTaskType.volunteer: ('heart', 'pink'),
    BuanTaskType.photo: ('camera', 'purple'),
    BuanTaskType.games: ('game', 'yellow'),
  };

  /// Başlıktaki sözcük → görünüm; sıra önemli ("Ankete katıl" anket, "Etkinliğe katıl" etkinlik).
  static const _titleWords = <(List<String>, (String, String))>[
    (['adım'], ('steps', 'green')),
    (['izle', 'video'], ('play', 'teal')),
    (['anket'], ('poll', 'pink')),
    (['cevapla', 'quiz', 'bilgi yarış'], ('question', 'pink')),
    (['giriş yap', 'uygulama giriş', 'uygulamaya gir'], ('phone', 'teal')),
    (['davet'], ('invite', 'yellow')),
    (['şans', 'çark'], ('gift', 'purple')),
    (['gönüllü'], ('heart', 'pink')),
    (['karekod', 'qr'], ('qr', 'purple')),
    (['fotoğraf', 'selfie'], ('camera', 'purple')),
    (['kitap', 'kütüphane'], ('book', 'purple')),
    (['etkinli', 'katıl'], ('calendar', 'yellow')),
  ];

  static (String, String)? _titleLook(String title) {
    for (final (words, look) in _titleWords) {
      if (words.any(title.contains)) return look;
    }
    return null;
  }
}
