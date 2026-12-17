import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../game_reward_note.dart';
import '../next_puzzle_countdown.dart';
import 'game_feedback.dart';
import 'game_gap_column.dart';
import 'game_motion.dart';
import 'game_surface.dart';

part 'game_result_medal.dart';
part 'game_result_parts.dart';

/// Sonuç ekranında tek istatistik: büyük değer, altında kısa etiket ("Süre", "Hamle").
@immutable
class GameStat {
  const GameStat({required this.label, required this.value, this.countTo, this.format, this.icon});

  /// Süre istatistiği: `1:23` yazar, saniye olarak sayar.
  GameStat.time({required String label, required Duration value, String? icon})
    : this(label: label, value: formatSeconds(value.inSeconds), countTo: value.inSeconds, format: formatSeconds, icon: icon);

  final String label;

  /// Son hâliyle gösterilen metin ("12", "1:23", "4/6").
  final String value;

  /// Verilirse değer ilk görünüşte 0'dan buna sayar; sayım bitince [value] yazılır.
  final int? countTo;

  /// Sayarken ara değerlerin metni (verilmezse binlik ayraçlı sayı). Ör. süre için [formatSeconds].
  final String Function(int)? format;

  /// Kutucuğun üstünde küçük renkli ikon (`AppIcons` / `GameIcons` yolu, ör. `AppIcons.clock`); verilmezse renkli çizgi.
  final String? icon;

  /// 83 → `1:23`, 3725 → `1:02:05`.
  static String formatSeconds(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    String two(int n) => n.toString().padLeft(2, '0');
    final h = s ~/ 3600;
    final m = s % 3600 ~/ 60;
    return h > 0 ? '$h:${two(m)}:${two(s % 60)}' : '$m:${two(s % 60)}';
  }
}

/// Her oyunun aynı sonuç ekranı. Sırayla: madalya (kazandıysa altın kupa, kaybettiyse maskot; belirerek), isteğe
/// bağlı vurgu hapı ([highlight], ör. "Yeni rekor!"), başlık, açıklama, istatistik kutucukları (2–3'lü ızgara, sayarak
/// artan), [preview] (çözülmüş ızgara vb.), [next] (günlük turdaki "sıradaki oyun" düğmesi), "Sonucu paylaş", puan
/// satırı ve yeni bulmacaya kalan süre. Parçalar sırayla yükselerek belirir ("Hareketi azalt"ta hemen).
///
/// Verilmeyen parça hiç çizilmez, boşluğu da kalmaz; hiçbir şey çizmeyen (yüksekliği 0) [next] de boşluk bırakmaz.
/// Geri sayım yalnız [nextAt] ile [now] (ya da [clock]) birlikte verilince çizilir: sınırsız (günlük olmayan) oyun
/// bunları vermez.
///
/// Kendisi kaydırmaz: `GameScaffold(scrollable: true, body: GameResultPanel(...))` içinde kullanılır.
///
/// Panel titreşim vermez, kutlama (konfeti) çizmez: [GameFeedback.win] ve `CelebrationOverlay` oyunun işidir, yalnız bitiş
/// anında (`vm.finishedNow`). Panel biten güne yeniden girişte de aynen çizilir; o zaman titreşim / kutlama olmaz. Yalnız
/// Paylaş düğmesine dokununca hafif dokunma titreşimi ([GameFeedback.tap]) verir.
class GameResultPanel extends StatefulWidget {
  const GameResultPanel({
    super.key,
    required this.success,
    required this.headline,
    this.caption,
    this.stats = const [],
    this.preview,
    this.note,
    this.shareText,
    this.game,
    this.nextAt,
    this.now,
    this.onNextDay,
    this.next,
    this.result,
    this.submitting = false,
    this.submitFailed = false,
    this.onRetry,
    this.clock,
    this.badgeIcon,
    this.highlight,
  });

  final bool success;

  /// Ör. "Tebrikler!" (`gameFrameWon`) / "Yarın yine dene" (`gameFrameTryTomorrow`).
  final String headline;
  final String? caption;
  final List<GameStat> stats;
  final Widget? preview;

  /// İstatistiklerin (ve [preview]'ün) altında kısa açıklama; ör. oyun bitti ama Günün Turu'nun "doğru" şartı tutmadı:
  /// `GameThresholdNote`. [success] oyunun kendi başarısıdır, not onu bozmaz.
  final Widget? note;

  /// Verilirse "Sonucu paylaş" düğmesi bunu paylaşır.
  final String? shareText;

  /// Oyunun katalog kaydı. Puansız oyunda (`reward == 0`) puan satırı hiç çizilmez ("Puan için giriş yap" gibi yanıltıcı
  /// satır çıkmasın). Puan satırının kendisi [result] / [submitting] / [submitFailed] ile çizilir.
  final Game? game;

  /// Yeni bulmacanın geleceği an; [now] (ya da [clock]) ile birlikte verilirse geri sayım çizilir.
  final DateTime? nextAt;

  /// Çizildiği anki saat (VM'nin `now`'u). Geri sayım bundan itibaren gerçek zamanla ilerler.
  final DateTime? now;

  /// Geri sayım bitince (gece yarısı): VM yeni güne geçer (`vm.checkDay`).
  final VoidCallback? onNextDay;

  /// Günlük turdaki "sıradaki oyun" düğmesinin yeri. Yerleşimde yüksekliği 0 çıkarsa (ör. `TourNextButton` turda olmayan
  /// oyunda `SizedBox.shrink`) üstündeki ve altındaki boşluk da kalmaz; ekran `next: null` ile aynı olur. Altına başka
  /// düğme de gelecekse ikisini [GameGapColumn] ile diz: tur düğmesi gizliyken aradaki boşluk da kalmaz.
  final Widget? next;

  /// Sunucunun puan yanıtı → `GameRewardNote` (+20 BUAN, "bu günün puanı alındı" …).
  final GameScoreResult? result;

  /// Sonuç gönderiliyor: "Sonucun gönderiliyor…".
  final bool submitting;

  /// Gönderim başarısız: uyarı + [onRetry] verilirse "Tekrar dene".
  final bool submitFailed;
  final VoidCallback? onRetry;

  /// Geri sayımın saat kaynağı (testte sahte saat: `() => vm.now`). Verilirse [now] yerine her saniye bundan okunur.
  final DateTime Function()? clock;

  /// Madalyanın ikonu (AppIcons yolu). Verilmezse kazanınca kupa, kaybedince maskot.
  final String? badgeIcon;

  /// Madalyanın altında yıldızlı vurgu hapı: "Yeni rekor!", "Kusursuz!" (oyunun kendi metni). Verilmezse çizilmez.
  final String? highlight;

  @override
  State<GameResultPanel> createState() => _GameResultPanelState();
}

class _GameResultPanelState extends State<GameResultPanel> {
  // [GameResultPanel.now] bir anlık değer: geri sayım o andan beri geçen gerçek süreyle ilerler.
  final Stopwatch _since = Stopwatch()..start();

  @override
  void didUpdateWidget(GameResultPanel old) {
    super.didUpdateWidget(old);
    if (old.now != widget.now) _since.reset();
  }

  DateTime _clock() => widget.clock?.call() ?? widget.now!.add(_since.elapsed);

  static void _noop() {}

  /// Parçaların sırayla girişi: her biri bir öncekinden biraz sonra, aşağıdan yükselerek.
  static const _stagger = Duration(milliseconds: 70);

  Future<void> _share(BuildContext context, String text) async {
    GameFeedback.tap();
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(text: text, sharePositionOrigin: box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size),
      );
    } on Object {
      // Paylaşım penceresi açılamadı (platform yok): sessizce geç.
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final p = context.palette;
    final l = context.l10n;
    final reward = _reward(context);
    final nextAt = w.nextAt;
    final share = w.shareText;
    final shareButton = share == null
        ? null
        : Builder(
            builder: (c) => AppButton.outline(label: l.gameWordShare, icon: AppIcons.share, onPressed: () => _share(c, share)),
          );
    // (üstündeki boşluk, parça): verilmeyen parça listeye hiç girmez.
    final parts = <(double, Widget)>[
      (0, _Medal(success: w.success, icon: w.badgeIcon)),
      if (w.highlight case final h? when h.isNotEmpty) (14, Center(child: _HighlightPill(text: h))),
      (
        14,
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(w.headline, textAlign: TextAlign.center, style: AppTypography.display(30, color: p.ink, height: 1.15)),
        ),
      ),
      if (w.caption case final caption? when caption.isNotEmpty)
        (6, Text(caption, textAlign: TextAlign.center, style: AppTypography.body(15, color: p.mut, height: 1.45))),
      if (w.stats.isNotEmpty) (22, _StatsGrid(stats: w.stats)),
      if (w.preview case final preview?) (20, preview),
      if (w.note case final note?) (16, note),
      // [next] hiçbir şey çizmezse (ör. oyun bugünün turunda değil) üstündeki boşluk da düşer, paylaş her zamanki yerinde.
      if (w.next case final next?)
        (0, GameGapColumn(top: 20, spacing: 10, children: [next, ?shareButton]))
      else if (shareButton != null)
        (20, shareButton),
      if (reward != null) (16, reward),
      if (nextAt != null && (w.now != null || w.clock != null))
        (16, NextPuzzleCountdown(nextAt: nextAt, now: _clock, onReached: w.onNextDay ?? _noop)),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (gap, part)) in parts.indexed) ...[
          if (i > 0) SizedBox(height: gap),
          // Madalya kendi girişini yapar; diğerleri sırayla yükselir (en çok 5 adım: uzun ekranda bekletmez).
          if (i == 0) part else GamePopIn(delay: _stagger * math.min(i, 5), from: 1, rise: 14, child: part),
        ],
      ],
    );
  }

  /// Puan satırı: gönderiliyor / puan yanıtı / gönderilemedi + Tekrar dene; puansız oyunda ya da durum yoksa null.
  Widget? _reward(BuildContext context) {
    final w = widget;
    if (w.game?.reward == 0) return null;
    final p = context.palette;
    final l = context.l10n;
    final r = w.result;
    if (w.submitting) {
      return Semantics(
        liveRegion: true,
        child: Text(l.gameWordSending, textAlign: TextAlign.center, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
      );
    }
    if (r != null) {
      // Puan satırı hiçbir şey çizmeyecekse (puan yok, uyarı yok) boşluğu da kalmasın.
      final empty = r.awarded <= 0 && !r.signInRequired && !r.pending && !r.alreadyClaimed;
      return empty ? null : GameRewardNote(result: r);
    }
    if (!w.submitFailed) return null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.errorSoft,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: p.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              l.gameWordSendFailed,
              textAlign: TextAlign.center,
              style: AppTypography.body(14, weight: FontWeight.w800, color: p.errorText, height: 1.35),
            ),
          ),
          if (w.onRetry != null) ...[
            const SizedBox(height: 10),
            AppButton(label: l.commonRetry, icon: AppIcons.refresh, size: AppButtonSize.medium, onPressed: w.onRetry),
          ],
        ],
      ),
    );
  }
}
