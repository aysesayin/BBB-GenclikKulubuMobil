import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../view_model/puzzle_view_model.dart';
import 'puzzle_motion.dart';

/// Süre şartının metni: tam dakikaysa "5 dk", değilse "4:30".
String puzzleLimitText(AppLocalizations l, int seconds) =>
    seconds % 60 == 0 ? l.gamePuzzleMinutes(seconds ~/ 60) : GameStat.formatSeconds(seconds);

/// Yapbozun üst şeridi: solda halkalı "5/16 parça yerinde", sağda hamle ve süre çipleri; altında yerindeki parçaların
/// çubuğu, oyun bugünün turundaysa süre şartı ("Tur için 5 dk içinde bitir") ve (puanlı oyunda) "Kazan +X BUAN". Dar
/// ekranda / büyük yazıda çipler alt satıra iner.
class PuzzleHud extends StatelessWidget {
  const PuzzleHud({super.key, required this.vm, required this.reward, this.inTour = false});

  final PuzzleViewModel vm;

  /// Bugün kazanılabilecek puan (0 → satır yok).
  final int reward;

  /// Oyun bugünün Günün Turu'nda: süre şartı satırı (şart varsa).
  final bool inTour;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final done = vm.placedCount;
    final total = vm.pieceCount;
    final ratio = total == 0 ? 0.0 : done / total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              label: l.gamePuzzleInPlace(done, total),
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ProgressRing(
                    value: ratio,
                    color: p.success,
                    size: 34,
                    stroke: 4,
                    child: AppIcon(GameIcons.puzzle, size: 15, color: p.successText, strokeWidth: 2.2),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$done/$total',
                            style: AppTypography.number(17, color: p.ink),
                          ),
                          TextSpan(
                            text: ' ${l.gamePuzzleInPlaceUnit}',
                            style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            GameStatBar(
              children: [
                GameStatChip(
                  icon: puzzleMovesIcon,
                  color: p.teal,
                  value: '${vm.moves}',
                  label: l.gamePuzzleMovesUnit(vm.moves),
                  semanticLabel: l.gameFrameStat(l.gameFrameStatMoves, '${vm.moves}'),
                ),
                PuzzleTimeChip(vm: vm),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
          child: AppProgressBar(value: ratio, color: p.success, height: 8),
        ),
        if (inTour && vm.hasTimeLimit) ...[
          const SizedBox(height: 10),
          PuzzleRuleHint(vm: vm),
        ],
        if (reward > 0) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const BuanCoin(size: 18),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  l.gameRewardUpTo(Fmt.number(reward)),
                  style: AppTypography.body(13, weight: FontWeight.w800, color: p.accentText),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Geçen süre çipi: ilk hamleyle başlar, saniyede bir yenilenir, resim tamamlanınca durur.
class PuzzleTimeChip extends StatefulWidget {
  const PuzzleTimeChip({super.key, required this.vm});

  final PuzzleViewModel vm;

  @override
  State<PuzzleTimeChip> createState() => _PuzzleTimeChipState();
}

class _PuzzleTimeChipState extends State<PuzzleTimeChip> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(PuzzleTimeChip old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.vm.timing) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final value = GameStat.formatSeconds(widget.vm.elapsed.inSeconds);
    return GameStatChip(
      icon: AppIcons.clock,
      color: p.purT,
      value: value,
      semanticLabel: l.gameFrameStat(l.gameFrameStatTime, value),
    );
  }
}

/// Turun süre şartı: "Tur için 5 dk içinde bitir"; süre dolunca çarpı ikonu ve "Tur süresi doldu; yapbozu yine
/// bitirebilirsin". Süre işlerken saniyede bir bakar (yalnız şart dolana kadar); metin değişince ekran okuyucu bir kez
/// okur ([GameRuleHint] canlı bölge).
class PuzzleRuleHint extends StatefulWidget {
  const PuzzleRuleHint({super.key, required this.vm});

  final PuzzleViewModel vm;

  @override
  State<PuzzleRuleHint> createState() => _PuzzleRuleHintState();
}

class _PuzzleRuleHintState extends State<PuzzleRuleHint> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(PuzzleRuleHint old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final vm = widget.vm;
    if (vm.timing && !vm.overTime) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        // Süre dolunca bir kez yeniden çizilir, sonra sayaç durur.
        if (widget.vm.overTime || !widget.vm.timing) {
          _tick?.cancel();
          _tick = null;
          setState(() {});
        }
      });
    } else {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = widget.vm;
    final over = vm.overTime;
    return GameRuleHint(
      text: over ? l.gamePuzzleRuleExceeded : l.gamePuzzleRule(puzzleLimitText(l, vm.threshold)),
      exceeded: over,
    );
  }
}
