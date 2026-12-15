part of '../live_story_service.dart';

/// Ücretsiz kurslar halkasının kaynağı ([LiveStoryService.freeCourses]): kaydı açık, başvurulabilen (kod ACIK ve yer
/// var) ve ücretsiz (`ucretliMi: false`) programlar. İstek Kayıt açık halkasınınkiyle aynıdır
/// (`programlar?sadeceKayitAcik=true`, aynı önbellek anahtarı; önbellekte ham yanıt durur, süzgeç burada).
///
/// Sıra: en yeni açılan önce; çeşitlilik için önce hem tesisi hem branşı (`sporDaliSlug`) yeni olanlar, sonra tesisi
/// yeni olanlar, sonra branşı yeni olanlar, en son kalanlar (canlıdaki ücretsizlerin çoğu yüzme: halka üç yüzme
/// programıyla dolmasın). Kayıt açık halkasındaki kurs `ring()`'de çıkarılabilsin diye [LiveStoryService.perSource]'un
/// iki katı aday döner. Segment ders kartıdır (dal, günler, saat, yaş), kartta "Ücretsiz" rozeti.
extension _FreeStories on LiveStoryService {
  Future<_Source> _freeCourses(String lang) async {
    final r = await _live.get(
      LiveEndpoints.programs,
      query: const {'sadeceKayitAcik': true, 'sayfa': 1, 'boyut': 100},
      parse: (d) => Json.list(d, (j) => j)
          .where((j) => j['ucretliMi'] == false && RegistrationMappers.status(j).canApply)
          .where((j) => ContentMappers.str(j['id']).isNotEmpty && ContentMappers.str(j['ad']).isNotEmpty)
          .toList(),
      cacheKey: 'stories.registrations',
    );
    DateTime opened(Map<String, dynamic> j) => RegistrationMappers.status(j).salesStart ?? DateTime(0);
    // Aynı anda açılanlar yanıt sırasını korur (sıralama kararlı olsun diye sıra numarasıyla).
    final indexed = [...?r.dataOrNull].indexed.toList()
      ..sort((a, b) {
        final c = opened(b.$2).compareTo(opened(a.$2));
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    final rows = [for (final (_, j) in indexed) j];
    String place(Map<String, dynamic> j) => ContentMappers.str(j['tesisAdi']);
    // Dalı olmayan (ör. kültür kursu) programın adı dal yerine geçer: dalsız kurslar birbirinin tekrarı sayılmaz.
    String branch(Map<String, dynamic> j) => switch (ContentMappers.str(j['sporDaliSlug'])) {
      '' => _freeTitle(j),
      final slug => slug,
    };
    final picked = <Map<String, dynamic>>[], places = <String>{}, branches = <String>{};
    final passes = <bool Function(Map<String, dynamic>)>[
      (j) => !places.contains(place(j)) && !branches.contains(branch(j)),
      (j) => !places.contains(place(j)),
      (j) => !branches.contains(branch(j)),
      (_) => true,
    ];
    for (final fits in passes) {
      for (final j in rows) {
        if (picked.length >= LiveStoryService.perSource * 2) break;
        if (picked.contains(j) || !fits(j)) continue;
        picked.add(j);
        places.add(place(j));
        branches.add(branch(j));
      }
    }
    return (
      slides: [
        for (final j in picked)
          LiveStoryService._registrationSlide(j, lang, idPrefix: 'ucretsiz-', tag: 'app.free', free: true),
      ],
      badge: '',
    );
  }

  static String _freeTitle(Map<String, dynamic> j) =>
      LiveStoryService._withoutPlace(ContentMappers.str(j['ad']), ContentMappers.str(j['tesisAdi']));
}
