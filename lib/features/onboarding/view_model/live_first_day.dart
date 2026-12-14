import 'dart:math' as math;

import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/auth/first_day_task.dart';
import '../../../data/models/buan/buan_task.dart';
import '../../../data/repositories/buan_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';

/// Canlı "İlk günün" verisi: kalemler, sunucuda tamamlananlar ve çevrimdışı önbellekten mi geldiği.
typedef LiveFirstDayData = ({List<FirstDayTask> tasks, Set<String> done, bool fromCache});

/// Canlı "İlk günün" listesi. Sunucuda liste ucu yok (`auth/first-day` canlıda boş döner); kalemler mock listesindeki
/// üç görevle aynı ve her biri canlıda çalışan ekranı açar: Fırsatlar (`firsatlar`), QR okut (tesis girişi), Davet Et
/// (`buan/davet-baglantim`). Başlık ve alt yazı l10n'dan (bkz. FirstDayTaskCard.liveCopy).
///
/// Tutar ve tamamlanma yalnız canlı veriden:
/// - QR okut → `TESIS_GELIS`, davet → `DAVET` BU'AN görevi (yaş sınırına takılmayanların en yüksek tutarı). Görev yoksa
///   ya da liste okunamazsa tutar gizlenir; liste yine açılır.
/// - Fırsat yakalamanın BU'AN ödülü yok → tutar hiç gösterilmez; Fırsatlarım'da (`firsatlarim`) kayıt varsa tamam.
/// - Dokunmak tamamlamaz (mock'taki cihaz işareti varsayımdır): görev yapılmış, onay bekliyor ya da dönem hakkı dolmuşsa
///   tamam sayılır.
class LiveFirstDay {
  LiveFirstDay(this._buan, this._opportunities);

  final BuanRepository _buan;
  final OpportunityRepository _opportunities;

  static const dealId = 'fd-first-deal';
  static const qrId = 'fd-qr-scan';
  static const inviteId = 'fd-invite';

  Future<LiveFirstDayData> load() async {
    final tasksCall = _buan.tasks();
    final mineCall = _opportunities.mine();
    final tasks = await tasksCall;
    final mine = await mineCall;
    // Çevrimdışı şeridi: görevler önbellekten geldiyse ya da ağ yoksa (kalemler yine uygulamadan çizilir).
    final (groups, fromCache) = switch (tasks) {
      Success(:final data, :final fromCache) => (data, fromCache),
      Failure(:final cached, :final error) => (cached ?? const <BuanTaskGroup>[], cached != null || error is NetworkException),
    };
    final all = [for (final g in groups) ...g.tasks];
    final qr = _look(all, BuanTaskType.qr);
    final invite = _look(all, BuanTaskType.invite);
    final claimed = switch (mine) {
      Success(:final data) => data.isNotEmpty,
      Failure(:final cached) => cached?.isNotEmpty ?? false,
    };
    return (
      tasks: [
        const FirstDayTask(id: dealId, title: '', icon: 'tag', route: Routes.opportunities),
        FirstDayTask(id: qrId, title: '', reward: qr.reward, icon: 'qr', route: Routes.qrScan),
        FirstDayTask(id: inviteId, title: '', reward: invite.reward, icon: 'gift', route: Routes.invite),
      ],
      done: {if (claimed) dealId, if (qr.done) qrId, if (invite.done) inviteId},
      fromCache: fromCache,
    );
  }

  /// [type] türündeki görevlerin tutarı ve kişinin yapıp yapmadığı. Yaş sınırına takılan görev bu kişiye puan vermez.
  static ({int reward, bool done}) _look(List<BuanTask> all, BuanTaskType type) {
    final of = [for (final t in all) if (t.type == type && t.lock != BuanTaskLock.age) t];
    return (
      reward: of.fold(0, (m, t) => math.max(m, t.points)),
      done: of.any(
        (t) => t.isDone || t.status == BuanTaskStatus.pending || t.lock == BuanTaskLock.limit || (t.progress ?? 0) > 0,
      ),
    );
  }
}
