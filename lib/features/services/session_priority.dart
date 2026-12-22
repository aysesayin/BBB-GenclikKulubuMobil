import '../../data/models/services/program_application.dart';

/// Seansın seçili kişiye göre durumu (site `utils/basvuruOnceligi.ts` `SeansUygunluk`, mobil-program-kayit §5).
class SessionFit {
  const SessionFit({this.fits = true, required this.open, required this.waitlist});

  /// Programın grubu (`gruplar`): boş yeri (`kalanKontenjan > 0`) ve bekleme listesi (`beklemeListesiAcikMi`).
  SessionFit.group(ApplicationGroup g, {this.fits = true}) : open = g.left > 0, waitlist = g.waitlistOpen;

  /// Kişi seansın şartlarına uyuyor (misafirde ya da uygunluk alınamadıysa `true`).
  final bool fits;

  /// Boş yeri var ve satışta.
  final bool open;

  /// Dolu ama bekleme (yedek) listesi açık.
  final bool waitlist;
}

/// Seans listelerinde öncelik: kişinin hemen kaydolabileceği seans başta, sonra bekleme listesi, en sonda seçilemeyen
/// (uygun değil, dolu, satışta değil, geçti). Seçilemeyen seans gizlenmez, nedeniyle sonda görünür.
enum SessionPriority {
  /// 0 · hemen kaydolunur.
  open,

  /// 1 · bekleme listesine yazılır.
  waitlist,

  /// 2 · seçilemez.
  unavailable;

  static SessionPriority of(SessionFit f) {
    if (!f.fits) return SessionPriority.unavailable;
    if (f.open) return SessionPriority.open;
    return f.waitlist ? SessionPriority.waitlist : SessionPriority.unavailable;
  }

  /// Kişi seçebilir (hemen ya da bekleme listesine).
  bool get selectable => this != SessionPriority.unavailable;
}

/// Önceliğe göre kararlı sıra: aynı öncelikte gelen sıra (saat, kullanıcının seçtiği sıra) korunur; girdi değişmez.
/// Liste kısaltılacaksa önce bu sıra uygulanır, sonra kısaltılır.
List<T> byPriority<T>(Iterable<T> items, SessionFit Function(T item) fitOf) {
  final ranked = [for (final (i, item) in items.indexed) (item: item, index: i, priority: SessionPriority.of(fitOf(item)).index)];
  ranked.sort((a, b) => a.priority != b.priority ? a.priority - b.priority : a.index - b.index);
  return [for (final r in ranked) r.item];
}
