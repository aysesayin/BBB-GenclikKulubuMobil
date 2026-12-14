import 'package:freezed_annotation/freezed_annotation.dart';

import '../buan/buan_task.dart';

part 'watch_video.freezed.dart';
part 'watch_video.g.dart';

/// Sıradaki video. Canlıda öteki yapılabilir `VIDEO_IZLE` görevleri ([availableAt] null, dokununca açılır); mock'ta
/// açılma zamanı olan kilitli video.
@freezed
abstract class UpcomingVideo with _$UpcomingVideo {
  const factory UpcomingVideo({required String id, required String title, DateTime? availableAt, @Default(0) int reward}) = _UpcomingVideo;

  factory UpcomingVideo.fromJson(Map<String, dynamic> json) => _$UpcomingVideoFromJson(json);
}

/// `GET /buan/videos/current` — İzle Kazan videosu.
@freezed
abstract class WatchVideo with _$WatchVideo {
  const factory WatchVideo({
    required String id,
    required String youtubeId,
    required String title,

    /// "BELEDİYE VİDEOSU" gibi kaynak etiketi (panelden; canlıda görevin `altBaslik`'ı).
    @Default('') String source,
    required int durationSec,
    required int reward,

    /// Sunucunun kabul ettiği izlenen saniye (kaldığı yerden devam).
    @Default(0) int watchedSec,
    @Default(false) bool completed,

    /// Tamamlama eşiği (0–1), varsayılan %90. Canlıda yalnız gösterim ve yedek: asıl eşik oturumun `gerekenSaniye`'si.
    @Default(0.9) double completeRatio,
    DateTime? nextAvailableAt,
    @Default(<UpcomingVideo>[]) List<UpcomingVideo> upNext,

    /// Bu dönemin izlemesi panel onayında (canlı `kisiDurumu: ONAY_BEKLIYOR`).
    @Default(false) bool pendingApproval,

    /// Kilit nedeni (canlı kişi durumu): yaş sınırı ([minAge] / [maxAge]) ya da dönem hakkı doldu ([nextAvailableAt]).
    @JsonKey(unknownEnumValue: BuanTaskLock.none) @Default(BuanTaskLock.none) BuanTaskLock lock,
    int? minAge,
    int? maxAge,
  }) = _WatchVideo;

  factory WatchVideo.fromJson(Map<String, dynamic> json) => _$WatchVideoFromJson(json);
}

/// `POST /buan/videos/{id}/complete` yanıtı. [pending]: puan panel onayında (canlı `ONAY_BEKLIYOR`); [awarded] 0.
@freezed
abstract class VideoCompleteResult with _$VideoCompleteResult {
  const factory VideoCompleteResult({@Default(0) int awarded, int? balance, DateTime? nextAvailableAt, @Default(false) bool pending}) =
      _VideoCompleteResult;

  factory VideoCompleteResult.fromJson(Map<String, dynamic> json) => _$VideoCompleteResultFromJson(json);
}

/// Canlı izleme oturumunun eşiği (`POST buan/gorevler/{kod}/izleme`): sunucunun ölçtüğü gereken süre ve en erken
/// tamamlama anı. Mock'ta oturum yok (null).
class WatchSession {
  const WatchSession({this.requiredSec, this.earliestCompleteAt});

  /// `gerekenSaniye`: oturum açıldıktan sonra geçmesi gereken süre (izleme yüzdesi × video süresi).
  final int? requiredSec;

  /// `enErkenTamamlamaAni`: bu andan önce `izleme/tamamla` 422 `buan.izleme_erken` döner.
  final DateTime? earliestCompleteAt;
}
