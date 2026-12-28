import '../../../../data/models/services/facility.dart';

/// Havuz süzgecinin kuralları — sitedeki `utils/spor-okulu-suzgec.ts` ile aynı (kullanıcı kararı 18 Ara 2026: "havuzlar
/// filtrelemesi webteki gibi olsun, yaş seçimi de kalsın"): tür, cinsiyet, kontenjan, gün (Hafta içi / Hafta sonu),
/// saat dilimi ve ücret sırası. Programın seanslarından **biri** seçili günlerden birinde ve seçili dilimlerden birinde
/// başlıyorsa program listelenir. Dönem ve yaş [PoolsViewModel]'de.

/// Cinsiyet seçimi: programın o türde en az bir seansı varsa eşleşir (cinsiyet kuralı olmayan seans "Karışık").
enum PoolGender {
  male('ERKEK'),
  female('KADIN'),
  mixed('KARISIK');

  const PoolGender(this.code);

  final String code;
}

/// "Boş yer var" = dolu değil; "Dolu" = kalan yer yok (bekleme listesi açık olsa da).
enum PoolCapacity { available, full }

/// Ücret sırası; seçilmezse önce kaydı açık olanlar (sayfanın kendi sırası).
enum PoolSort { priceAsc, priceDesc }

/// Hafta içi (Pzt–Cum) / Hafta sonu (Cmt–Paz).
enum WeekPart {
  weekdays([1, 2, 3, 4, 5]),
  weekend([6, 7]);

  const WeekPart(this.days);

  final List<int> days;
}

/// Seansın başlangıç saatine göre: Sabah < 12:00, Öğle 12:00–17:00, Akşam ≥ 17:00.
enum DayTime { morning, noon, evening }

/// Tür seçeneği: programın kategorisi ("Yüzme Bilen Üye"; türü yoksa [PoolFilters.otherType]) ve program sayısı.
typedef PoolTypeOption = ({String key, int count});

abstract final class PoolFilters {
  /// Türü olmayan programların anahtarı (ekranda "Diğer").
  static const otherType = '';

  /// Programın türü: kategori adı (canlı `kategoriAdi`); yoksa [otherType].
  static String typeOf(ServiceItem i) => i.shortTitle;

  /// Türler (verilen programlardan), program sayısı çoktan aza, eşitlikte ada göre. Seçili tür listede yoksa 0 sayıyla
  /// eklenir: başka havuza ya da döneme geçince seçim sessizce kaybolmasın.
  static List<PoolTypeOption> types(Iterable<ServiceItem> items, {String? selected}) {
    final counts = <String, int>{};
    for (final i in items) {
      counts.update(typeOf(i), (n) => n + 1, ifAbsent: () => 1);
    }
    if (selected != null) counts.putIfAbsent(selected, () => 0);
    final list = [for (final MapEntry(:key, :value) in counts.entries) (key: key, count: value)];
    list.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.key.compareTo(b.key);
    });
    return list;
  }

  static bool matchesType(ServiceItem i, String? type) => type == null || typeOf(i) == type;

  /// Cinsiyet listesi yoksa (eski yanıt, mock) tek cinsiyet bilgisine bakılır.
  static bool matchesGender(ServiceItem i, PoolGender? gender) {
    if (gender == null) return true;
    final genders = i.genders.isNotEmpty ? i.genders : [if (i.genderOnly.isNotEmpty) i.genderOnly];
    return genders.contains(gender.code);
  }

  static bool matchesCapacity(ServiceItem i, PoolCapacity? capacity) => switch (capacity) {
        null => true,
        PoolCapacity.available => !i.full,
        PoolCapacity.full => i.full,
      };

  /// "09:30" → sabah (< 12), öğle (12–17), akşam (≥ 17).
  static DayTime dayTime(String start) {
    final hour = int.tryParse(start.split(':').first) ?? 0;
    return hour < 12 ? DayTime.morning : (hour < 17 ? DayTime.noon : DayTime.evening);
  }

  /// Seans saatleri; liste yoksa (mock) ders günleri + ortak başlangıç saati.
  static List<WeeklySlot> slotsOf(ServiceItem i) =>
      i.slots.isNotEmpty ? i.slots : [for (final d in i.weekdays) WeeklySlot(day: d, start: i.startTime)];

  /// Seanslarından biri seçili günlerden birinde ve seçili dilimlerden birinde başlıyorsa eşleşir; boş seçim = hepsi.
  /// Saati bilinmeyen seans saat seçiminde eşleşmez.
  static bool matchesWhen(ServiceItem i, Set<WeekPart> parts, Set<DayTime> times) {
    if (parts.isEmpty && times.isEmpty) return true;
    final days = {for (final p in parts) ...p.days};
    return slotsOf(i).any(
      (s) => (days.isEmpty || days.contains(s.day)) && (times.isEmpty || (s.start.isNotEmpty && times.contains(dayTime(s.start)))),
    );
  }

  /// Ücret sırası; ücretsiz program 0 TL sayılır, eşit ücrette gelen sıra korunur.
  static List<ServiceItem> sorted(List<ServiceItem> items, PoolSort? sort) {
    if (sort == null) return items;
    final dir = sort == PoolSort.priceAsc ? 1 : -1;
    num price(ServiceItem i) => i.isFree ? 0 : i.price;
    final indexed = items.indexed.toList()
      ..sort((a, b) {
        final byPrice = dir * price(a.$2).compareTo(price(b.$2));
        return byPrice != 0 ? byPrice : a.$1.compareTo(b.$1);
      });
    return [for (final (_, i) in indexed) i];
  }
}
