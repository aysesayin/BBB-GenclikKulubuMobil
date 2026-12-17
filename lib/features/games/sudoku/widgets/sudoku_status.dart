import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../data/sudoku_rules.dart';
import '../view_model/sudoku_view_model.dart';

/// Izgaranın üstündeki durum satırı: solda tek durum çipi (dolu kare sayısı; çakışma varsa yerine kırmızı, ikonlu
/// çakışma sayısı), sağda işleyen süre; oyun bugünün turundaysa altında hata şartı ("Tur için en çok 3 hata · şu an 1";
/// aşılınca çarpı ikonu ve "yine çözebilirsin"); en altta puan ipucu ya da (ızgara dolu ama çakışmalıysa) düzeltme
/// çağrısı. Satır kısa tutulur: büyük yazıda ve yatay ekranda da ızgaraya ve tuşlara yer kalsın.
class SudokuStatus extends StatelessWidget {
  const SudokuStatus({super.key, required this.vm, this.reward = 0, this.inTour = false});

  final SudokuViewModel vm;
  final int reward;

  /// Oyun bugünün Günün Turu'nda: hata şartı satırı görünür.
  final bool inTour;

  /// Uyarı üçgeni (çakışma).
  static const alertIcon = 'M12 3.5 21.5 20h-19zM12 10v4.5M12 17.2h.01';

  /// Durum satırının en büyük yazı ölçeği (çipler ve tek satırlık uyarılar; 1,5 kat 21 px'e kadar büyür).
  static const maxScale = 1.5;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final clashes = vm.conflicts.length;
    final full = vm.isFull && !vm.finished;
    final chip = clashes > 0
        ? Semantics(
            liveRegion: true,
            child: _Pill(icon: alertIcon, text: l.gameSudokuConflicts(clashes), error: true),
          )
        : _Pill(icon: GameIcons.sudoku, text: l.gameSudokuFilled(vm.filledCount, SudokuRules.cells));
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: maxScale,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(child: chip),
              const SizedBox(width: 8),
              SudokuClock(vm: vm),
            ],
          ),
          if (inTour) ...[
            const SizedBox(height: 8),
            GameRuleHint(
              text: vm.mistakes > vm.threshold
                  ? l.gameSudokuRuleExceeded(vm.mistakes)
                  : l.gameSudokuRule(vm.threshold, vm.mistakes),
              exceeded: vm.mistakes > vm.threshold,
            ),
          ],
          if (full) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                l.gameSudokuFullWithConflicts,
                style: AppTypography.body(14, weight: FontWeight.w800, color: p.errorText, height: 1.3),
              ),
            ),
          ] else if (reward > 0) ...[
            const SizedBox(height: 8),
            Text(
              l.gameRewardUpTo(Fmt.number(reward)),
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.accentText),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, this.error = false});

  final String icon, text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = error ? p.errorText : p.ink;
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: error ? p.errorSoft : p.sf,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: error ? p.error : p.line, width: error ? 1.5 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: AppIcon(icon, size: 16, color: error ? p.error : p.mut)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: AppTypography.body(14, weight: FontWeight.w900, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// İşleyen süre (saniyede bir yenilenir). Ekran okuyucu "Süre: 3:42" okur; her saniye duyurmaz.
class SudokuClock extends StatefulWidget {
  const SudokuClock({super.key, required this.vm});

  final SudokuViewModel vm;

  @override
  State<SudokuClock> createState() => _SudokuClockState();
}

class _SudokuClockState extends State<SudokuClock> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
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
    final text = GameStat.formatSeconds(widget.vm.elapsed.inSeconds);
    return Semantics(
      label: l.gameFrameStat(l.gameFrameStatTime, text),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.pill)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(AppIcons.clock, size: 16, color: p.mut),
            const SizedBox(width: 6),
            Text(text, style: AppTypography.number(15, color: p.ink)),
          ],
        ),
      ),
    );
  }
}
