part of '../live_story_service.dart';

/// Kuponların halkasının kaynağı ([LiveStoryService.claims]; yalnız oturum açıkken istenir): yakalanmış, henüz
/// kullanılmamış ve süresi [_window] gün içinde dolan fırsat kodları, en yakın biten önce, en çok
/// [LiveStoryService.perSource].
///
/// - Kaynak `firsatlarim?durum=AKTIF` (`FirsatimOzeti`). Sunucu süzmese de yalnız `AKTIF` ve kullanım anı olmayanlar.
/// - Son kullanma anı `sonKullanmaAni`: sunucu onu talep anı + kod geçerlilik süresi ile fırsat bitişinin erkeni
///   olarak hesaplar. Süresiz kod (alan boş) bitmeyeceği için halkaya girmez.
/// - Kalan gün takvim günüdür ([StorySlide.count]; bugün biten 0).
/// - Aynı fırsatın birden çok kodu varsa en yakın biteni gösterilir; "Kodu göster" aynı fırsatın kodunu açar.
/// - Özette kategori yok: kartta kategori ikonu boş kalır.
/// - Segment fırsat ekranına açılır; yakalanmış fırsatta orada "Kodumu göster" var.
extension _ClaimStories on LiveStoryService {
  /// Halkaya giren en uzak bitiş: bugünden itibaren kaç takvim günü.
  static const _window = 7;

  Future<_Source> _expiringClaims(String lang) async {
    if (!LiveFeatures.on(LiveDomain.opportunities)) return LiveStoryService._empty;
    final r = await _live.get(
      LiveEndpoints.myOpportunities,
      // Sunucu aktifleri son kullanması yakın önce sıralar: ilk sayfa yeter.
      query: const {'durum': 'AKTIF', 'sayfa': 1, 'boyut': 20},
      parse: (d) => [
        for (final j in Json.list(d, (j) => j))
          if (ContentMappers.str(j['durum']).toUpperCase() == 'AKTIF' && ContentMappers.str(j['kullanimAni']).isEmpty)
            (
              item: OpportunityMappers.walletItem(j),
              qr: OpportunityMappers.claimType(j['kullanimModeli']) == ClaimType.qr,
            ),
      ],
      cacheKey: 'stories.claims',
    );
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    int daysLeft(DateTime at) {
      final e = at.toLocal();
      return DateTime(e.year, e.month, e.day).difference(today).inDays;
    }

    final rows = [
      for (final (:item, :qr) in [...?r.dataOrNull])
        if (item.expiresAt case final ends?
            when ends.isAfter(now) &&
                daysLeft(ends) <= _window &&
                item.opportunityId.isNotEmpty &&
                (item.title.isNotEmpty || item.brand.isNotEmpty))
          (item: item, qr: qr, ends: ends),
    ]..sort((a, b) => a.ends.compareTo(b.ends));
    final opportunities = <String>{};
    final chosen = [
      for (final row in rows)
        if (opportunities.add(row.item.opportunityId)) row,
    ].take(LiveStoryService.perSource);
    return (
      slides: [
        for (final (:item, :qr, :ends) in chosen)
          StorySlide(
            id: 'kupon-${item.id.isEmpty ? item.opportunityId : item.id}',
            tag: 'app.claim',
            title: item.title.isNotEmpty ? item.title : item.brand,
            body: [
              item.brand,
              item.discountLabel,
              _left(daysLeft(ends), lang),
            ].where((s) => s.trim().isNotEmpty).join(' · '),
            ctaLabel: 'app.showCode',
            link: AppLink(type: 'claim', id: item.opportunityId),
            theme: 'teal',
            art: 'claim',
            stamp: item.discountLabel,
            tone: item.tone,
            label: item.brand,
            logo: item.logoText,
            logoUrl: item.logoUrl,
            usage: qr ? 'qr' : 'code',
            endsAt: ends,
            count: daysLeft(ends),
          ),
      ],
      badge: '',
    );
  }

  /// Gövdedeki kalan süre ("son 2 gün"); kartta aynı bilgi yerelleştirilmiş şeritte.
  static String _left(int days, String lang) => switch ((lang, days)) {
    ('en', 0) => 'ends today',
    ('en', 1) => 'ends tomorrow',
    ('en', _) => 'last $days days',
    ('ar', 0) => 'ينتهي اليوم',
    ('ar', 1) => 'ينتهي غدًا',
    ('ar', 2) => 'باقٍ يومان',
    ('ar', _) => days <= 10 ? 'باقٍ $days أيام' : 'باقٍ $days يومًا',
    ('de', 0) => 'endet heute',
    ('de', 1) => 'endet morgen',
    ('de', _) => 'noch $days Tage',
    ('ru', 0) => 'заканчивается сегодня',
    ('ru', 1) => 'заканчивается завтра',
    ('ru', _) => 'ещё $days дн.',
    ('zh', 0) => '今天结束',
    ('zh', 1) => '明天结束',
    ('zh', _) => '还剩 $days 天',
    (_, 0) => 'bugün bitiyor',
    (_, 1) => 'yarın bitiyor',
    _ => 'son $days gün',
  };
}
