import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../game_reward_note.dart';
import '../next_puzzle_countdown.dart';
import 'game_feedback.dart';
import 'game_gap_column.dart';
import 'game_motion.dart';
import 'game_surface.dart';

/// Sonuç ekranında tek istatistik: büyük değer, altında kısa etiket ("Süre", "Hamle").
@immutable
class GameStat {
  const GameStat({required this.label, required this.value, this.countTo, this.format});

  /// Süre istatistiği: `1:23` yazar, saniye olarak sayar.
  GameStat.time({required String label, required Duration value})
    : this(label: label, value: formatSeconds(value.inSeconds), countTo: value.inSeconds, format: formatSeconds);

  final String label;

  /// Son hâliyle gösterilen metin ("12", "1:23", "4/6").
  final String value;

  /// Verilirse değer ilk görünüşte 0'dan buna sayar; sayım bitince [value] yazılır.
  final int? countTo;

  /// Sayarken ara değerlerin metni (verilmezse binlik ayraçlı sayı). Ör. süre için [formatSeconds].
  final String Function(int)? format;

  /// 83 → `1:23`, 3725 → `1:02:05`.
  static String formatSeconds(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    String two(int n) => n.toString().padLeft(2, '0');
    final h = s ~/ 3600;
    final m = s % 3600 ~/ 60;
    return h > 0 ? '$h:${two(m)}:${two(s % 60)}' : '$m:${two(s % 60)}';
  }
}

/// Her oyunun aynı sonuç ekranı. Sırayla: başarı / bitti rozeti (belirerek), başlık, açıklama, istatistik satırı (2–4),
/// [preview] (çözülmüş ızgara vb.), [next] (günlük turdaki "sıradaki oyun" düğmesi), "Sonucu paylaş", puan satırı ve
/// yeni bulmacaya kalan süre. Verilmeyen parça hiç çizilmez, boşluğu da kalmaz; hiçbir şey çizmeyen (yüksekliği 0) [next]
/// de boşluk bırakmaz.
///
/// Kendisi kaydırmaz: `GameScaffold(scrollable: true, body: GameResultPanel(...))` içinde kullanılır. Kazanma
/// titreşimini ([GameFeedback.win]) ve kutlamayı oyun bitiş anında kendisi verir; bu panel yeniden açılışta da çizilir.
class GameResultPanel extends StatefulWidget {
  const GameResultPanel({
    super.key,
    required this.success,
    required this.headline,
    this.caption,
    this.stats = const [],
    this.preview,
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
  });

  final bool success;

  /// Ör. "Tebrikler!" (`gameFrameWon`) / "Yarın yine dene" (`gameFrameTryTomorrow`).
  final String headline;
  final String? caption;
  final List<GameStat> stats;
  final Widget? preview;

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

  /// Rozet ikonu (AppIcons yolu); varsayılan başarıda onay, değilse yenile.
  final String? badgeIcon;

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
      (0, GamePopIn(child: _Badge(success: w.success, icon: w.badgeIcon))),
      (
        14,
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(w.headline, textAlign: TextAlign.center, style: AppTypography.display(28, color: p.ink)),
        ),
      ),
      if (w.caption case final caption? when caption.isNotEmpty)
        (6, Text(caption, textAlign: TextAlign.center, style: AppTypography.body(15, color: p.mut, height: 1.4))),
      if (w.stats.isNotEmpty) (20, _StatsRow(stats: w.stats)),
      if (w.preview case final preview?) (20, preview),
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
        for (final (i, (gap, part)) in parts.indexed) ...[if (i > 0) SizedBox(height: gap), part],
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
    return Column(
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
          AppButton(label: l.commonRetry, size: AppButtonSize.medium, onPressed: w.onRetry),
        ],
      ],
    );
  }
}

/// Başarı / bitti rozeti: yumuşak zeminli daire, ortada çizgi ikon. Anlamı başlık taşır (ekran okuyucu atlar).
class _Badge extends StatelessWidget {
  const _Badge({required this.success, this.icon});

  final bool success;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: Center(
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: success ? p.successSoft : p.sf2,
            shape: BoxShape.circle,
            border: Border.all(color: success ? p.success.withValues(alpha: .35) : p.line, width: 1.5),
          ),
          alignment: Alignment.center,
          child: AppIcon(icon ?? (success ? AppIcons.check : AppIcons.refresh), size: 34, color: success ? p.successText : p.mut, strokeWidth: 2.6),
        ),
      ),
    );
  }
}

/// İstatistik satırı: tek kart içinde eşit sütunlar. Dar ekranda / büyük yazıda sütunlar iki satıra bölünür.
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});

  final List<GameStat> stats;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 3.0);
    return GameSurface(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: LayoutBuilder(
        builder: (context, c) {
          final minCell = 76 * scale;
          var cols = stats.length;
          while (cols > 1 && c.maxWidth / cols < minCell) {
            cols--;
          }
          // 4 istatistik 3+1 değil 2+2 dizilir.
          if (stats.length == 4 && cols == 3) cols = 2;
          final rows = [for (var i = 0; i < stats.length; i += cols) stats.sublist(i, math.min(i + cols, stats.length))];
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final s in row) Expanded(child: _StatCell(stat: s)),
                    for (var k = row.length; k < cols; k++) const Spacer(),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.stat});

  final GameStat stat;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTypography.number(26, color: p.ink, height: 1.1);
    final countTo = stat.countTo;
    final value = countTo == null
        ? Text(stat.value, maxLines: 1, style: style)
        : GameCountUp(value: countTo, style: style, format: (n) => n == countTo ? stat.value : (stat.format?.call(n) ?? Fmt.number(n)));
    return Semantics(
      label: context.l10n.gameFrameStat(stat.label, stat.value),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: value),
            const SizedBox(height: 2),
            Text(
              stat.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
            ),
          ],
        ),
      ),
    );
  }
}
