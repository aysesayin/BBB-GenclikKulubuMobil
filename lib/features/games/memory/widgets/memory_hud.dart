import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../view_model/memory_game_view_model.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';

/// Dönen iki ok (24×24): hamle çipi.
const _movesIcon = 'M4 12a8 8 0 0 1 14-5.3M18 3v4h-4M20 12a8 8 0 0 1-14 5.3M6 21v-4h4';

/// Oyun sürerken üst şerit: hamle · süre · eşleşen çift · en iyi çipleri (sığmazsa alt satıra kırılır), altında
/// eşleşen çiftlerin ilerleme çubuğu. Dokunulmaz; ekran okuyucu her çipi "etiket: değer" diye okur.
class MemoryHud extends StatelessWidget {
  const MemoryHud({super.key, required this.vm});

  final MemoryGameViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final best = vm.best;
    final matched = vm.matchedPairs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GameStatBar(
          children: [
            GameStatChip(
              icon: _movesIcon,
              color: p.teal,
              value: '${vm.moves}',
              label: l.gameMemoryMovesUnit(vm.moves),
              semanticLabel: l.gameFrameStat(l.gameFrameStatMoves, '${vm.moves}'),
            ),
            _ElapsedChip(vm: vm, running: vm.started && !vm.finished),
            GameStatChip(
              icon: GameIcons.memory,
              color: p.pink,
              value: '$matched/${vm.pairs}',
              label: l.gameMemoryPairsUnit,
              semanticLabel: l.gameFrameStat(l.gameMemoryStatPairs, '$matched/${vm.pairs}'),
            ),
            GameStatChip(
              icon: AppIcons.trophy,
              color: vm.isNewBest ? p.successText : p.accentText,
              value: best == null ? '–' : '$best',
              semanticLabel: l.gameFrameStat(
                l.gameFrameStatBest,
                best == null ? l.gameMemoryBestNone : l.gameMemoryMoves(best),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
          child: AppProgressBar(value: vm.pairs == 0 ? 0 : matched / vm.pairs, color: p.success, height: 8),
        ),
      ],
    );
  }
}

/// Geçen süre; oyun sürerken yarım saniyede bir yenilenir, bitince son eşleşmedeki değerde durur.
class _ElapsedChip extends StatefulWidget {
  const _ElapsedChip({required this.vm, required this.running});

  final MemoryGameViewModel vm;
  final bool running;

  @override
  State<_ElapsedChip> createState() => _ElapsedChipState();
}

class _ElapsedChipState extends State<_ElapsedChip> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_ElapsedChip old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.running) {
      _tick ??= Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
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
    final time = GameStat.formatSeconds(widget.vm.elapsed.inSeconds);
    return GameStatChip(
      icon: AppIcons.clock,
      color: context.palette.purT,
      value: time,
      semanticLabel: l.gameFrameStat(l.gameFrameStatTime, time),
    );
  }
}
