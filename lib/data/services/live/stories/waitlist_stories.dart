part of '../live_story_service.dart';

/// Bekleme listesi yer teklifinin halkada kullanılan alanları (`BeklemeTeklifiDto`). `ApplicationMappers.offer` ile
/// aynı alanlar (o eşleyici bu kütüphanede içe aktarılmıyor), ek olarak program kimliği (dal, kategori, başlangıç için)
/// ve teklif anı (kartta kalan süre çubuğu).
/// [pending]: sunucu yalnız yanıt bekleyen teklifi döner; yine de durum ya da yanıt anı gelirse yanıtlanmış sayılır.
typedef _WaitlistOffer = ({
  String id,
  String programId,
  String title,
  String place,
  String group,
  DateTime? deadline,
  DateTime? offeredAt,
  bool pending,
});

/// Sıra sende halkasının kaynağı ([LiveStoryService.waitlist]; yalnız oturum açıkken istenir): bekleme listesinden
/// açılan, yanıt bekleyen ve süresi geçmemiş yer teklifleri (`GET bekleme-teklifleri`), son yanıt anı en yakın önce,
/// en çok [LiveStoryService.perSource]. Segment "Yer açıldı" kartıdır (program, tesis, kalan süre) ve Başvurularım'ı
/// açar: teklif orada, Aktif sekmesinin başında kabul edilir ya da reddedilir.
///
/// Teklif listesi önbelleğe alınmaz: ağ hatasında saklı liste bu arada yanıtlanmış ya da süresi geçmiş teklifi
/// gösterebilirdi (hata → halka yok). Dal, kategori ve başlangıç program detayından (`programlar/{id}`, herkese açık)
/// eklenir; detay okunamazsa teklif bunlarsız gösterilir.
extension _WaitlistStories on LiveStoryService {
  Future<_Source> _waitlistOffers(String lang) async {
    if (!LiveFeatures.on(LiveDomain.services)) return LiveStoryService._empty;
    final r = await _live.get(LiveEndpoints.waitlistOffers, parse: (d) => Json.list(d, _offer));
    final now = _now();
    final offers = [
      for (final o in r.dataOrNull ?? const <_WaitlistOffer>[])
        if (o.id.isNotEmpty && o.title.isNotEmpty && o.pending && (o.deadline?.isAfter(now) ?? false)) o,
    ]..sort((a, b) => a.deadline!.compareTo(b.deadline!));
    final shown = offers.take(LiveStoryService.perSource).toList();
    if (shown.isEmpty) return LiveStoryService._empty;
    final programs = await Future.wait([for (final o in shown) _waitlistProgram(o.programId)]);
    return (slides: [for (final (i, o) in shown.indexed) _waitlistSlide(o, programs[i], now, lang)], badge: '');
  }

  /// Teklifin programı (`ProgramDetayDto`); kimlik yoksa ya da okunamazsa null.
  Future<Map<String, dynamic>?> _waitlistProgram(String id) async {
    if (id.isEmpty) return null;
    final r = await _live.get(
      LiveEndpoints.program(id),
      parse: (d) => ContentMappers.programBySlug(Json.map(d)),
      cacheKey: 'stories.program.$id',
    );
    return r.dataOrNull;
  }

  static _WaitlistOffer _offer(Map<String, dynamic> j) {
    final status = ContentMappers.str(j['durum']).toUpperCase();
    return (
      id: ContentMappers.str(j['id']),
      programId: ContentMappers.str(j['programId']),
      title: ContentMappers.str(j['programAdi']).trim(),
      place: ContentMappers.str(j['tesisAdi']).trim(),
      group: ContentMappers.str(j['grupAdi']).trim(),
      deadline: DateTime.tryParse(ContentMappers.str(j['sonYanitZamani'])),
      offeredAt: DateTime.tryParse(ContentMappers.str(j['teklifTarihi'])),
      pending: (status.isEmpty || status == 'BEKLIYOR') && j['yanitZamani'] == null,
    );
  }

  /// "Yer açıldı" segmenti: başlıkta program (tesis adı tekrarlanmaz), gövdede tesis ve son onay anı
  /// ("Hüdavendigar · yarın 18:00'e kadar onayla"). Dal ve kategori kartın ikonu ve etiketi; grup [StorySlide.stamp].
  static StorySlide _waitlistSlide(_WaitlistOffer o, Map<String, dynamic>? program, DateTime now, String lang) {
    final p = program ?? const <String, dynamic>{};
    final deadline = o.deadline!;
    return StorySlide(
      id: 'teklif-${o.id}',
      tag: 'app.waitlist',
      title: LiveStoryService._withoutPlace(o.title, o.place),
      body: [o.place, _due(deadline.toLocal(), now, lang)].where((s) => s.isNotEmpty).join(' · '),
      ctaLabel: 'app.confirmSpot',
      link: AppLink(type: 'applications', id: o.id),
      theme: 'fresh',
      art: 'waitlist',
      motif: ContentMappers.str(p['sporDaliSlug']),
      label: ContentMappers.str(p['kategoriAdi']),
      stamp: o.group,
      place: o.place,
      endsAt: deadline,
      startsAt: ContentMappers.dateTime(p['baslangicTarihi'], p['baslangicSaati']),
      publishedAt: o.offeredAt,
    );
  }

  /// Son onay anı: "bugün 18:00'e kadar onayla", "yarın 17:00'ye kadar onayla", "18 Aralık 09:30'a kadar onayla";
  /// İngilizcede "confirm by 18:00 tomorrow", "confirm by December 18, 09:30".
  static String _due(DateTime at, DateTime now, String lang) {
    final days = (DateTime(at.year, at.month, at.day).difference(DateTime(now.year, now.month, now.day)).inHours / 24)
        .round();
    final time = Fmt.time(at, lang);
    if (lang != 'tr') {
      final date = Fmt.dayMonth(at, lang);
      return switch ((lang, days)) {
        ('ar', 0) => 'أكّد قبل $time اليوم',
        ('ar', 1) => 'أكّد قبل $time غدًا',
        ('ar', _) => 'أكّد قبل $date، $time',
        ('de', 0) => 'bis heute $time bestätigen',
        ('de', 1) => 'bis morgen $time bestätigen',
        ('de', _) => 'bis $date, $time bestätigen',
        ('ru', 0) => 'подтверди до $time сегодня',
        ('ru', 1) => 'подтверди до $time завтра',
        ('ru', _) => 'подтверди до $date, $time',
        ('zh', 0) => '请在今天 $time 前确认',
        ('zh', 1) => '请在明天 $time 前确认',
        ('zh', _) => '请在$date $time 前确认',
        (_, 0) => 'confirm by $time today',
        (_, 1) => 'confirm by $time tomorrow',
        _ => 'confirm by $date, $time',
      };
    }
    final day = switch (days) {
      0 => 'bugün',
      1 => 'yarın',
      _ => Fmt.dayMonth(at, lang),
    };
    return '$day $time${_dative(at)} kadar onayla';
  }

  /// Saatin yönelme eki, okunuşun son sözcüğüne göre: 18:00 → 'e (sekiz), 17:00 → 'ye (yedi), 18:30 → 'a (otuz).
  static String _dative(DateTime at) {
    final n = at.minute != 0 ? at.minute : at.hour;
    // bir, iki, üç, dört, beş, altı, yedi, sekiz, dokuz
    const ones = ['', "'e", "'ye", "'e", "'e", "'e", "'ya", "'ye", "'e", "'a"];
    // sıfır, on, yirmi, otuz, kırk, elli
    const tens = ["'a", "'a", "'ye", "'a", "'a", "'ye"];
    return n % 10 != 0 ? ones[n % 10] : tens[n ~/ 10];
  }
}
