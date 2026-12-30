import '../../../../core/network/api_endpoints.dart';
import '../../../models/services/facility.dart';
import '../../../models/services/registration_status.dart';
import '../../../models/services/session.dart';
import '../../../models/services/sports.dart';
import 'place_mappers.dart';
import 'profile_mappers.dart';
import 'registration_mappers.dart';

/// Canlı DTO (Türkçe camelCase) → mevcut freezed model. Saf fonksiyonlar; eksik
/// alanlarda modelin `@Default` değeri kalır. Kaynak: `TesisDto.cs`, `ProgramDto.cs`,
/// `TakvimDto.cs` (bbb-bbbgenclikkulubu).
abstract final class LiveJson {
  static String str(Map<String, dynamic> j, String k, [String fallback = '']) => (j[k] as String?) ?? fallback;
  static num number(Map<String, dynamic> j, String k, [num fallback = 0]) => (j[k] as num?) ?? fallback;
  static int integer(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.toInt() ?? fallback;
  static bool flag(Map<String, dynamic> j, String k, [bool fallback = false]) => (j[k] as bool?) ?? fallback;
  static List<String> strings(Map<String, dynamic> j, String k) => ((j[k] as List?) ?? const []).whereType<String>().toList();
  static List<Map<String, dynamic>> maps(Object? v) =>
      ((v as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();

  /// Programın görünen konumu: tesisin adı, tesissiz programda girilen yer (`yer`); ikisi de yoksa boş.
  static String place(Map<String, dynamic> j) {
    final name = str(j, 'tesisAdi').trim();
    return name.isNotEmpty ? name : str(j, 'yer').trim();
  }

  /// `DateOnly` (`yyyy-MM-dd`) veya ISO 8601.
  static DateTime? date(Object? v) => v is String ? DateTime.tryParse(v) : null;

  /// `DateOnly` + `TimeOnly` (`HH:mm:ss`) → yerel [DateTime].
  static DateTime? dateTime(Object? day, Object? time) {
    final d = date(day);
    if (d == null) return null;
    final parts = (time as String? ?? '').split(':');
    final h = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return DateTime(d.year, d.month, d.day, h, m);
  }

  /// Pastel karo indeksi (1–6): kimlikten kararlı türetilir, sunucuda karşılığı yok.
  static int tile(String id) => id.isEmpty ? 3 : (id.codeUnits.fold<int>(0, (s, c) => (s * 31 + c) & 0x7fffffff) % 6) + 1;

  static String ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// `GET tesisler` → [PoolCatalog]. Havuz süzgeci: branş adı/slug'ında "yüz" geçen tesisler;
/// hiçbiri eşleşmezse tüm tesisler (test ortamında branş verisi eksik olabilir).
abstract final class FacilityMappers {
  static bool _isPool(Map<String, dynamic> j) =>
      LiveJson.strings(j, 'branslar').any((b) => b.toLowerCase().contains('yüz') || b.toLowerCase().contains('yuz'));

  /// [openCounts]: tesis kimliği → kaydı açık yüzme hizmeti sayısı ([openSwimCounts]); null → sayı bilinmiyor.
  static Pool pool(Map<String, dynamic> j, {Map<String, int>? openCounts}) {
    final id = LiveJson.str(j, 'id');
    final address = LiveJson.str(j, 'adres');
    final kapak = j['kapak'];
    final medyaId = kapak is Map ? (kapak['medyaId'] as String? ?? '') : '';
    return Pool(
      id: id,
      name: LiveJson.str(j, 'ad'),
      // Adresteki son Bursa ilçesi ("…, 16580 Gürsu/Bursa" → "Gürsu"); bulunamazsa adres.
      district: HomeContentMappers.district(address) ?? address,
      typeLabel: LiveJson.strings(j, 'branslar').join(' · '),
      tile: LiveJson.tile(id),
      // Kart küçük olduğu için 800 boyu istenir (tesis kartlarıyla aynı).
      imageUrl: medyaId.isEmpty ? null : '${LiveEndpoints.mediaUrl(medyaId)}?boy=800',
      openCount: openCounts == null ? null : openCounts[id] ?? 0,
    );
  }

  /// [acikProgramlar]: `programlar?sadeceKayitAcik=true` satırları (antrenörün seçtikleri de gelir); null → sayı yok.
  static PoolCatalog poolCatalog(
    List<Map<String, dynamic>> tesisler, {
    List<Map<String, dynamic>>? acikProgramlar,
    List<Map<String, dynamic>> tesissizProgramlar = const [],
  }) {
    final pools = tesisler.where(_isPool).toList();
    final counts = acikProgramlar == null ? null : openSwimCounts(acikProgramlar);
    final offSite = offSiteSwim(tesissizProgramlar);
    // TODO(varsayım): yaş kuralları ve günlük yüzme onayı canlıda tesis bazlı değil, kategori/kriter bazlı → model varsayılanı.
    return PoolCatalog(
      items: [
        ...(pools.isEmpty ? tesisler : pools).map((j) => pool(j, openCounts: counts)),
        if (offSite.isNotEmpty)
          Pool(id: offSitePoolId, name: '', tile: 4, openCount: counts == null ? null : offSite.where(_openForAll).length),
      ],
    );
  }

  /// Tesise bağlı olmayan yüzme programları (`programlar?tesissiz=true`). Eski sunucu süzgeci bilmez ve bütün
  /// programları döndürür: tesisi olan satır atılır. Etkinlikler etkinlik listesindedir, burada yer almaz.
  static List<Map<String, dynamic>> offSiteSwim(Iterable<Map<String, dynamic>> programlar) => [
    for (final p in programlar)
      if (LiveJson.str(p, 'tesisId').isEmpty && isSwim(p) && !_isEvent(p)) p,
  ];

  static bool _isEvent(Map<String, dynamic> j) =>
      LiveJson.str(j, 'kategoriTipi').toUpperCase() == 'ETKINLIK' || LiveJson.str(j, 'kategoriKodu').toUpperCase() == 'ETKINLIK';

  /// Kaydı şu an açık ve antrenörün seçmediği program.
  static bool _openForAll(Map<String, dynamic> p) =>
      LiveJson.str(p, 'kayitModeli').toUpperCase() != 'DAVETLI' && RegistrationMappers.status(p).code == RegistrationCode.open;

  /// Tesis başına kaydı şu an açık yüzme programı sayısı; antrenörün seçtikleri (DAVETLI) sayılmaz.
  static Map<String, int> openSwimCounts(List<Map<String, dynamic>> programlar) {
    final counts = <String, int>{};
    for (final p in programlar) {
      if (!isSwim(p) || !_openForAll(p)) continue;
      final id = LiveJson.str(p, 'tesisId');
      if (id.isNotEmpty) counts[id] = (counts[id] ?? 0) + 1;
    }
    return counts;
  }

  /// Yüzme programı mı: `sporDaliSlug` "yuzme"; slug yoksa havuz kategori kodu (HAVUZ_…).
  static bool isSwim(Map<String, dynamic> j) {
    final branch = LiveJson.str(j, 'sporDaliSlug').toLowerCase();
    if (branch.isNotEmpty) return branch.contains('yuz') || branch.contains('yüz');
    return LiveJson.str(j, 'kategoriKodu').toUpperCase().startsWith('HAVUZ');
  }

  /// `ProgramOzetDto` → [ServiceItem]. Fiyat birimi kategori koduna göre: seans/serbest yüzme → seans, aksi dönem.
  static ServiceItem serviceItem(Map<String, dynamic> j, {String facilityId = ''}) {
    final id = LiveJson.str(j, 'id');
    final code = LiveJson.str(j, 'kategoriKodu').toUpperCase();
    final perSession = code.contains('SEANS') || code.contains('SERBEST') || code.contains('TOPLU');
    final capacity = LiveJson.integer(j, 'kontenjan');
    // Belgedeki "10/60" = dolu / toplam (seans hücresi ve sunucunun `KontenjanGosterimi` de böyle). Dolu, kalandan
    // türer: paylaşımlı havuzda `kalanKontenjan` havuzun kalanıdır, yalnız bu programın kaydı değil.
    final taken = (capacity - LiveJson.integer(j, 'kalanKontenjan', capacity)).clamp(0, capacity);
    final group = SportsMappers.termGroup(LiveJson.str(j, 'ustDonemAdi'));
    final termName = LiveJson.str(j, 'donemAdi');
    final model = LiveJson.str(j, 'kayitModeli').toUpperCase();
    final days = (j['seansGunleri'] as List?)?.isNotEmpty ?? false ? j['seansGunleri'] as List : (j['dersGunleri'] as List? ?? const []);
    final genders = LiveJson.strings(j, 'cinsiyetler').map((g) => g.toUpperCase()).toSet();
    final pool = _poolLooks[code];
    return ServiceItem(
      id: id,
      title: LiveJson.str(j, 'ad'),
      facilityId: facilityId,
      tags: [
        for (final t in [LiveJson.str(j, 'kategoriAdi'), termName])
          if (t.isNotEmpty) t,
        if (LiveJson.flag(j, 'kayitAlinabilirMi')) '$taken / $capacity',
      ],
      price: LiveJson.flag(j, 'ucretliMi', true) ? LiveJson.number(j, 'ucret') : 0,
      priceUnit: perSession ? PriceUnit.session : PriceUnit.term,
      tile: pool?.$2 ?? LiveJson.tile(id),
      icon: pool?.$1 ?? iconFor(code: code, branch: LiveJson.str(j, 'sporDaliSlug')),
      registration: RegistrationMappers.status(j),
      shortTitle: LiveJson.str(j, 'kategoriAdi'),
      termId: LiveJson.str(j, 'donemId'),
      termLabel: termName.isEmpty ? '' : SportsMappers.shortTermLabel(termName, group),
      termGroup: group,
      termStart: LiveJson.date(j['baslangicTarihi']),
      termEnd: LiveJson.date(j['bitisTarihi']),
      minAge: (j['minYas'] as num?)?.toInt(),
      maxAge: (j['maksYas'] as num?)?.toInt(),
      weekdays: ({for (final d in days.whereType<num>()) d.toInt()}.where((d) => d >= 1 && d <= 7).toList()..sort()),
      startTime: _sameStart(LiveJson.maps(j['seansSaatleri'])),
      remaining: j['kalanKontenjan'] is num ? (j['kalanKontenjan'] as num).toInt() : null,
      invited: model == 'DAVETLI',
      sessionSale: model == 'SEANS',
      genderOnly: genders.length == 1 && (genders.first == 'KADIN' || genders.first == 'ERKEK') ? genders.first : '',
      genders: [for (final g in const ['ERKEK', 'KADIN', 'KARISIK']) if (genders.contains(g)) g],
      slots: _weeklySlots(j, days),
      // Sitedeki `doluMu`: günlük girişte (SEANS) kontenjan seanstadır, program hiç dolu sayılmaz.
      full: model != 'SEANS' && capacity > 0 && LiveJson.integer(j, 'kalanKontenjan', capacity) <= 0,
      branch: LiveJson.str(j, 'sporDaliSlug'),
      place: LiveJson.str(j, 'tesisAdi').trim().isEmpty ? LiveJson.str(j, 'yer').trim() : '',
    );
  }

  /// Haftalık seans saatleri (site `seansSaatleriOku`): `seansSaatleri`; yoksa (eski yanıt) ders günleri +
  /// `baslangicSaati`. Gün dışı değerler atılır, saat "HH:mm"e kısaltılır.
  static List<WeeklySlot> _weeklySlots(Map<String, dynamic> j, List<Object?> days) {
    final raw = LiveJson.maps(j['seansSaatleri']);
    final source = raw.isNotEmpty
        ? [for (final s in raw) (s['gun'], LiveJson.str(s, 'baslangic'))]
        : [for (final d in days) (d, LiveJson.str(j, 'baslangicSaati'))];
    return [
      for (final (day, start) in source)
        if ((day is num ? day.toInt() : int.tryParse('$day')) case final d? when d >= 1 && d <= 7)
          WeeklySlot(day: d, start: start.length >= 5 ? start.substring(0, 5) : start),
    ];
  }

  /// Havuz hizmetleri sabit sırada (üye, kurs, spor okulu, engelli saati; diğerleri sunucu sırasıyla sonda).
  static List<Map<String, dynamic>> poolOrder(Iterable<Map<String, dynamic>> programlar) {
    final keys = _poolLooks.keys.toList();
    int rank(Map<String, dynamic> j) {
      final i = keys.indexOf(LiveJson.str(j, 'kategoriKodu').toUpperCase());
      return i < 0 ? keys.length : i;
    }

    final indexed = programlar.indexed.toList()
      ..sort((a, b) {
        final byRank = rank(a.$2).compareTo(rank(b.$2));
        return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
      });
    return [for (final (_, j) in indexed) j];
  }

  /// Havuz hizmetlerinin ikonu ve karo rengi kategori koduna göre (her havuzda aynı hizmet aynı görünür).
  static const _poolLooks = {
    'HAVUZ_BILEN_UYE': ('swim', 4),
    'HAVUZ_BILMEYEN_KURS': ('lifebuoy', 6),
    'HAVUZ_SPOR_OKULU': ('medal', 5),
    'HAVUZ_ENGELLI_SAATI': ('accessible', 2),
  };

  /// Bütün seanslar aynı saatte başlıyorsa "HH:mm"; yoksa ya da farklıysa boş.
  static String _sameStart(List<Map<String, dynamic>> slots) {
    final starts = {
      for (final s in slots)
        if (LiveJson.str(s, 'baslangic').length >= 5) LiveJson.str(s, 'baslangic').substring(0, 5),
    };
    return starts.length == 1 ? starts.first : '';
  }

  static String iconFor({required String code, required String branch}) {
    final b = branch.toLowerCase();
    if (b.contains('tenis') || b.contains('pickleball')) return 'tennis';
    if (code == 'KURS' || code == 'ATOLYE') return 'cap';
    if (code.contains('YUZME') || b.contains('yuz')) return 'wave';
    return 'users';
  }

  /// `ProgramOzetDto` (sporDali=tenis) → [TennisProduct]. [tesisler]: `tesisler` satırları kimliğe göre (ilçe ve kapak
  /// fotoğrafı); tesis bulunamazsa ilçe boş, fotoğraf yok. Ücret birimi: seansla satılan (kort kiralama) seans başına,
  /// diğerleri dönem başına.
  static TennisProduct tennisProduct(Map<String, dynamic> j, {Map<String, Map<String, dynamic>> tesisler = const {}}) {
    final id = LiveJson.str(j, 'id');
    final subtitle = LiveJson.str(j, 'ozet');
    final category = LiveJson.str(j, 'kategoriAdi');
    final model = LiveJson.str(j, 'kayitModeli').toUpperCase();
    final code = LiveJson.str(j, 'kategoriKodu').toUpperCase();
    final facilityId = LiveJson.str(j, 'tesisId');
    final tesis = tesisler[facilityId];
    final address = tesis == null ? '' : LiveJson.str(tesis, 'adres');
    final kapak = tesis?['kapak'];
    final medyaId = kapak is Map ? (kapak['medyaId'] as String? ?? '') : '';
    final days = (j['seansGunleri'] as List?)?.isNotEmpty ?? false ? j['seansGunleri'] as List : (j['dersGunleri'] as List? ?? const []);
    final slots = LiveJson.maps(j['seansSaatleri']);
    final perSession = model == 'SEANS' || code.contains('SEANS') || code.contains('SERBEST') || code.contains('TOPLU');
    final paid = LiveJson.flag(j, 'ucretliMi', true);
    return TennisProduct(
      id: id,
      itemId: id,
      name: LiveJson.str(j, 'ad'),
      subtitle: subtitle.isNotEmpty ? subtitle : category,
      tile: LiveJson.tile(id),
      category: category,
      facilityId: facilityId,
      facility: tesis == null ? LiveJson.place(j) : LiveJson.str(j, 'tesisAdi', LiveJson.str(tesis, 'ad')),
      district: address.isEmpty ? '' : HomeContentMappers.district(address) ?? '',
      // Kart geniş (ekran eni) olduğu için 800 boyu istenir (havuz kartlarıyla aynı).
      facilityImageUrl: medyaId.isEmpty ? null : '${LiveEndpoints.mediaUrl(medyaId)}?boy=800',
      minAge: (j['minYas'] as num?)?.toInt(),
      maxAge: (j['maksYas'] as num?)?.toInt(),
      weekdays: ({for (final d in days.whereType<num>()) d.toInt()}.where((d) => d >= 1 && d <= 7).toList()..sort()),
      start: SportsMappers._hhmm(j['baslangicSaati']),
      end: SportsMappers._hhmm(j['bitisSaati']),
      slotMinutes: slots.isEmpty ? null : _slotMinutes(slots.first),
      firstDay: LiveJson.date(j['baslangicTarihi']),
      lastDay: LiveJson.date(j['bitisTarihi']),
      price: !paid ? 0 : (j['ucret'] as num?),
      priceUnit: perSession ? PriceUnit.session : PriceUnit.term,
      registration: RegistrationMappers.status(j),
      remaining: (j['kalanKontenjan'] as num?)?.toInt(),
      sessionSale: model == 'SEANS',
    );
  }

  /// Seans süresi (dk): `{baslangic: "08:00:00", bitis: "09:00:00"}` → 60; okunamazsa null.
  static int? _slotMinutes(Map<String, dynamic> slot) {
    int? minutes(String v) {
      final parts = v.split(':');
      if (parts.length < 2) return null;
      final h = int.tryParse(parts[0]), m = int.tryParse(parts[1]);
      return h == null || m == null ? null : h * 60 + m;
    }

    final a = minutes(LiveJson.str(slot, 'baslangic')), b = minutes(LiveJson.str(slot, 'bitis'));
    return a == null || b == null || b <= a ? null : b - a;
  }
}

/// `programlar/{id}/takvim` + `programlar/{id}` + `profil` + `profil/cocuklar` → [SessionWeek].
abstract final class SessionMappers {
  static DayStatus dayStatus(String? ozelGunTipi) => switch (ozelGunTipi) {
    null || '' => DayStatus.open,
    'RESMI_TATIL' => DayStatus.holiday,
    'HAVUZ_BAKIM' => DayStatus.maintenance,
    'KURUM_IPTALI' => DayStatus.closed,
    _ => DayStatus.closed,
  };

  static SlotStatus slotStatus(String durum, {required bool satilabilir, required int kalan}) => switch (durum) {
    'ACIK' => satilabilir || kalan > 0 ? SlotStatus.open : SlotStatus.full,
    'DOLU' => SlotStatus.full,
    'BAKIM' => SlotStatus.maintenance,
    'TATIL' => SlotStatus.holiday,
    'IPTAL' => SlotStatus.cancelled,
    _ => SlotStatus.unknown,
  };

  /// Seans (`SeansCinsiyeti`: KARMA | BAY | BAYAN, takvim `cinsiyet`), katılımcı (`KatilimciCinsiyeti` /
  /// `Cinsiyet`: ERKEK | KADIN | BELIRTILMEMIS) ve program sınırı (`CinsiyetSiniri`: HEPSI | ERKEK | KADIN; kart
  /// `cinsiyetler`de HEPSI = KARISIK) değerlerinin hepsi tanınır.
  static Gender gender(String? v) => switch (v?.toUpperCase()) {
    'ERKEK' || 'BAY' => Gender.male,
    'KADIN' || 'BAYAN' => Gender.female,
    'HEPSI' || 'KARMA' || 'KARISIK' => Gender.mixed,
    'BELIRTILMEMIS' => Gender.unknown,
    _ => Gender.unknown,
  };

  static SessionDay day(Map<String, dynamic> g) =>
      SessionDay(date: LiveJson.date(g['tarih']) ?? DateTime(1970), status: dayStatus(g['ozelGunTipi'] as String?));

  static SessionSlot slot(Map<String, dynamic> g, Map<String, dynamic> s) {
    final start = LiveJson.dateTime(g['tarih'], s['baslangicSaati']) ?? DateTime(1970);
    final end = LiveJson.dateTime(g['tarih'], s['bitisSaati']) ?? start.add(const Duration(hours: 1));
    final capacity = LiveJson.integer(s, 'kontenjan');
    final booked = LiveJson.integer(s, 'kayitliSayisi');
    final remaining = LiveJson.integer(s, 'kalanKontenjan', capacity - booked);
    return SessionSlot(
      id: LiveJson.str(s, 'id'),
      start: start,
      end: end,
      label: LiveJson.str(s, 'programAdi'),
      gender: gender(s['cinsiyet'] as String?) == Gender.unknown ? Gender.mixed : gender(s['cinsiyet'] as String?),
      price: LiveJson.number(s, 'ucret'),
      capacity: capacity,
      booked: booked,
      status: slotStatus(LiveJson.str(s, 'durum'), satilabilir: LiveJson.flag(s, 'satilabilirMi'), kalan: remaining),
      closedBy: _closedBy(s),
      saleClosed: remaining > 0 && LiveJson.str(s, 'durum') == 'ACIK' && !LiveJson.flag(s, 'satilabilirMi', true),
      waitlistOpen: LiveJson.flag(s, 'yedekAcik'),
    );
  }

  /// Satılamayan seansın program kaynaklı nedeni (`programKayitKodu`, ACIK dışı); seans kendi durumuyla kapalıysa
  /// (dolu, iptal, tatil) ya da satılabiliyorsa null.
  static RegistrationCode? _closedBy(Map<String, dynamic> s) {
    final raw = s['programKayitKodu'];
    if (raw == null || LiveJson.flag(s, 'satilabilirMi', true)) return null;
    final c = RegistrationMappers.code(raw);
    return c == RegistrationCode.open ? null : c;
  }

  /// [from]–[to] aralığı dışındaki günler atılır (sunucu istenen aralıktan fazlasını döndürebilir).
  static SessionWeek week({
    required String programId,
    required List<Map<String, dynamic>> takvim,
    Map<String, dynamic>? program,
    Map<String, dynamic>? profile,
    List<Map<String, dynamic>> children = const [],
    DateTime? from,
    DateTime? to,
  }) {
    bool inRange(DateTime d) =>
        (from == null || !d.isBefore(DateTime(from.year, from.month, from.day))) &&
        (to == null || d.isBefore(DateTime(to.year, to.month, to.day).add(const Duration(days: 1))));
    final days = takvim.map(day).where((d) => inRange(d.date)).toList();
    final slots = [
      for (final g in takvim)
        if (inRange(LiveJson.date(g['tarih']) ?? DateTime(1970)))
          for (final s in LiveJson.maps(g['seanslar']))
            if (programId.isEmpty || LiveJson.str(s, 'programId') == programId) slot(g, s),
    ];
    final p = program ?? const <String, dynamic>{};
    final uygunluk = (p['uygunluk'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    final code = LiveJson.str(p, 'kategoriKodu').toUpperCase();
    // TODO(varsayım): yüzme beyanı kriteri program detayında ayrı dönmüyor; yüzme kategorisi/branşında istenir.
    final swim = code.contains('YUZME') || LiveJson.str(p, 'sporDaliSlug').toLowerCase().contains('yuz');
    final viewer = profile == null ? null : participant(profile, relation: Relation.self);
    return SessionWeek(
      itemId: programId,
      title: LiveJson.str(p, 'ad', slots.firstOrNull?.label ?? ''),
      facilityName: LiveJson.place(p),
      rules: ItemRules(
        requiresSwimConfirmation: swim,
        minAge: (uygunluk['minYas'] as num?)?.toInt(),
        maxAge: (uygunluk['maksYas'] as num?)?.toInt(),
      ),
      viewerAge: viewer?.age,
      viewerGender: viewer?.gender ?? Gender.unknown,
      participants: [
        ?viewer,
        ...children.map((c) => participant(c, relation: Relation.child)),
      ],
      days: days,
      slots: slots,
      registration: program == null ? null : RegistrationMappers.status(p),
      seriesId: p['seriId'] as String?,
    );
  }

  /// `VatandasDto` / `CocukProfiliDto` → [Participant]. Yaş: `yas` alanı yoksa doğum tarihinden.
  static Participant participant(Map<String, dynamic> j, {required Relation relation}) {
    final birth = LiveJson.date(j['dogumTarihi']);
    final now = DateTime.now();
    var age = LiveJson.integer(j, 'yas', -1);
    if (age < 0 && birth != null) {
      age = now.year - birth.year;
      if (DateTime(now.year, birth.month, birth.day).isAfter(now)) age--;
    }
    return Participant(
      id: LiveJson.str(j, 'id'),
      name: relation == Relation.self ? '${LiveJson.str(j, 'ad')} ${LiveJson.str(j, 'soyad')}'.trim() : LiveJson.str(j, 'ad'),
      age: age < 0 ? null : age,
      gender: gender(j['cinsiyet'] as String?),
      relation: relation,
      surname: relation == Relation.self ? '' : LiveJson.str(j, 'soyad').trim(),
      avatarUrl: ProfileMappers.avatarUrl(j['avatarUrl']),
    );
  }
}

/// `spor-dallari` + `donemler` + `kategoriler` + `programlar` → [SportsCatalog].
abstract final class SportsMappers {
  /// Dönem: ad üst dönem adıyla başlıyorsa o kısım atılır ("2026-2027 Kış Spor Okulları 5. Dönem" → "5. Dönem"); üst
  /// dönem seçicide başlık olur.
  static SportTerm term(Map<String, dynamic> j) {
    final group = termGroup(LiveJson.str(j, 'ustDonemAdi'));
    return SportTerm(
      id: LiveJson.str(j, 'id'),
      label: shortTermLabel(LiveJson.str(j, 'ad'), group),
      group: group,
      start: LiveJson.date(j['baslangicTarihi']),
      end: LiveJson.date(j['bitisTarihi']),
    );
  }

  /// "2026-2027-Yetişkin Kış Sezonu" → "2026-2027 Yetişkin Kış Sezonu".
  static String termGroup(String s) => s.trim().replaceFirstMapped(RegExp(r'^(\d{4}\s*[-–]\s*\d{4})\s*[-–]\s*'), (m) => '${m[1]} ');

  /// [name]'in başındaki [group] (boşluk / tire farkı gözetmeden) atılır; geriye bir şey kalmazsa ad olduğu gibi.
  ///
  /// Üst dönem adın başında tam geçmiyorsa (canlıda "2026-2027 Kış Spor Okulları 9. Dönem Hafta Sonu" ⊂
  /// "… Hafta Sonu", "… 8. Dönem" ⊂ "… Yüzme"): adın başındaki ve sonundaki, üst dönemde de geçen sözcükler atılır;
  /// geriye yalnız "N. Dönem" kalırsa o kullanılır, yoksa ad olduğu gibi.
  static String shortTermLabel(String name, String group) {
    const sep = r'[\s\-–]+';
    final words = group.split(RegExp(sep)).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return name;
    final m = RegExp('^\\s*${words.map(RegExp.escape).join(sep)}[\\s\\-–:·,]*', caseSensitive: false).firstMatch(name);
    final rest = m == null ? '' : name.substring(m.end).trim();
    if (rest.isNotEmpty) return rest;

    final inGroup = words.map((w) => w.toLowerCase()).toSet();
    final tokens = name.trim().split(RegExp(sep)).where((w) => w.isNotEmpty).toList();
    var from = 0, to = tokens.length;
    while (from < to && inGroup.contains(tokens[from].toLowerCase())) {
      from++;
    }
    while (to > from && inGroup.contains(tokens[to - 1].toLowerCase())) {
      to--;
    }
    final core = tokens.sublist(from, to).join(' ');
    return from > 0 && RegExp(r'^\d+\.\s*Dönem$').hasMatch(core) ? core : name;
  }

  /// Yaş grubu canlıda kavram değil; kategorilerin (minYas, maksYas) çiftlerinden türetilir.
  static String ageGroupId(Map<String, dynamic> kategori) => 'age-${kategori['minYas'] ?? 'x'}-${kategori['maksYas'] ?? 'x'}';

  static List<AgeGroup> ageGroups(List<Map<String, dynamic>> kategoriler) {
    final seen = <String, AgeGroup>{};
    for (final k in kategoriler) {
      final id = ageGroupId(k);
      final min = (k['minYas'] as num?)?.toInt(), max = (k['maksYas'] as num?)?.toInt();
      seen.putIfAbsent(
        id,
        () => AgeGroup(
          id: id,
          label: switch ((min, max)) {
            (null, null) => 'Tüm yaşlar',
            (final a?, null) => '$a+ yaş',
            (null, final b?) => '$b yaş ve altı',
            (final a?, final b?) => '$a–$b yaş',
          },
        ),
      );
    }
    return seen.values.toList();
  }

  /// [yasGruplari] (`yas-gruplari`, panelden yönetilen gruplar) doluysa süzgeç onlardır: program kendi yaş gruplarına
  /// (`yasGruplari`), grubu yoksa yaş aralığı örtüşen gruplara düşer. Boşsa (eski sunucu) kategorilerden türetilir.
  static SportsCatalog catalog({
    required List<Map<String, dynamic>> sporDallari,
    required List<Map<String, dynamic>> donemler,
    required List<Map<String, dynamic>> kategoriler,
    required List<Map<String, dynamic>> programlar,
    List<Map<String, dynamic>> yasGruplari = const [],
  }) {
    final terms = donemler.map(term).toList();
    final termIds = {for (final t in terms) t.id};
    final termByName = {for (final d in donemler) LiveJson.str(d, 'ad'): LiveJson.str(d, 'id')};
    // Dönemsiz program (`donemId` ve `donemAdi` boş) seçicide kendi satırında toplanır.
    bool termless(Map<String, dynamic> p) => LiveJson.str(p, 'donemId').isEmpty && LiveJson.str(p, 'donemAdi').isEmpty;
    String termOf(Map<String, dynamic> p) {
      if (termless(p)) return noTermId;
      final id = LiveJson.str(p, 'donemId');
      return termIds.contains(id) ? id : termByName[LiveJson.str(p, 'donemAdi')] ?? '';
    }
    final slugs = {for (final b in sporDallari) LiveJson.str(b, 'slug')};
    if (programlar.any((p) => termless(p) && slugs.contains(LiveJson.str(p, 'sporDaliSlug')))) {
      terms.add(const SportTerm(id: noTermId, label: ''));
    }
    final ageByCategory = {for (final k in kategoriler) LiveJson.str(k, 'ad'): ageGroupId(k)};
    List<String> agesOf(Map<String, dynamic> p) =>
        yasGruplari.isEmpty ? [ageByCategory[LiveJson.str(p, 'kategoriAdi')] ?? ''] : _programAgeGroups(p, yasGruplari);
    final branches = [
      for (final b in sporDallari)
        SportBranch(
          id: LiveJson.str(b, 'id'),
          name: LiveJson.str(b, 'ad'),
          icon: LiveJson.str(b, 'ikon', LiveJson.str(b, 'slug', 'ball')),
          tile: LiveJson.tile(LiveJson.str(b, 'id')),
          offers: [
            for (final p in programlar)
              if (LiveJson.str(p, 'sporDaliSlug') == LiveJson.str(b, 'slug'))
                for (final age in agesOf(p)) offer(p, termId: termOf(p), ageGroupId: age),
          ],
        ),
    ];
    final ages = yasGruplari.isEmpty
        ? ageGroups(kategoriler)
        : [for (final y in yasGruplari) AgeGroup(id: LiveJson.str(y, 'id'), label: LiveJson.str(y, 'ad'))];
    return SportsCatalog(terms: terms, ageGroups: ages, branches: branches);
  }

  /// Program (`ProgramOzetDto`) → [BranchOffer]. `kayitModeli` SEANS değilse (spor okulu DONEMLIK, ya da alan yok)
  /// takvimde seans yoktur: program sayfası açılır.
  static BranchOffer offer(Map<String, dynamic> p, {required String termId, required String ageGroupId}) => BranchOffer(
    termId: termId,
    ageGroupId: ageGroupId,
    itemId: LiveJson.str(p, 'id'),
    left: LiveJson.integer(p, 'kalanKontenjan'),
    sessionSale: LiveJson.str(p, 'kayitModeli').toUpperCase() == 'SEANS',
    facility: LiveJson.place(p),
    minAge: (p['minYas'] as num?)?.toInt(),
    maxAge: (p['maksYas'] as num?)?.toInt(),
    days: [for (final d in (p['dersGunleri'] as List?) ?? const []) if (d is num) d.toInt()],
    start: _hhmm(p['baslangicSaati']),
    end: _hhmm(p['bitisSaati']),
  );

  /// "12:00:00" → "12:00".
  static String _hhmm(Object? v) {
    final s = v is String ? v : '';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  static List<String> _programAgeGroups(Map<String, dynamic> p, List<Map<String, dynamic>> groups) {
    final own = [for (final y in LiveJson.maps(p['yasGruplari'])) LiveJson.str(y, 'id')].where((id) => id.isNotEmpty).toList();
    if (own.isNotEmpty) return own;
    final min = (p['minYas'] as num?)?.toInt(), max = (p['maksYas'] as num?)?.toInt();
    return [
      for (final g in groups)
        if (_overlaps(min, max, (g['minYas'] as num?)?.toInt(), (g['maksYas'] as num?)?.toInt())) LiveJson.str(g, 'id'),
    ];
  }

  /// İki yaş aralığı kesişiyor mu (null = sınırsız).
  static bool _overlaps(int? aMin, int? aMax, int? bMin, int? bMax) =>
      (aMax == null || bMin == null || bMin <= aMax) && (bMax == null || aMin == null || aMin <= bMax);
}
