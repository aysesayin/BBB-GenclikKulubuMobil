import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../speed_tap_format.dart';
import '../view_model/speed_tap_view_model.dart';

/// Oyunun üst kartı: solda büyük süre sayacı (salise; yanlışta kırmızı ve yanında "+1 sn"), sağda sarı "Sıradaki"
/// rozeti, altta 25 sayının ilerleme çubuğu. [compact] → yatay ekranda dar sütun (rozet sayacın altına iner).
class SpeedTapHud extends StatelessWidget {
  const SpeedTapHud({super.key, required this.vm, this.compact = false});

  final SpeedTapViewModel vm;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final timer = _TimerBlock(vm: vm);
    final next = _NextBadge(next: vm.phase == SpeedTapPhase.playing ? vm.next : null);
    return GameSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact) ...[
            timer,
            const SizedBox(height: 12),
            next,
          ] else
            Row(
              children: [
                Expanded(child: timer),
                const SizedBox(width: 12),
                next,
              ],
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppProgressBar(
                  value: vm.done / SpeedTapViewModel.count,
                  height: 8,
                  semanticsLabel: l.gameTapProgressLabel,
                  semanticsValue: l.gameTapProgress(vm.done, SpeedTapViewModel.count),
                ),
              ),
              const SizedBox(width: 10),
              ExcludeSemantics(
                child: Text(
                  l.gameTapProgress(vm.done, SpeedTapViewModel.count),
                  style: AppTypography.number(13, weight: FontWeight.w800, color: p.mut),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "SÜRE" etiketi + her karede yenilenen sayaç. Yalnız bu parça her karede yeniden çizilir.
class _TimerBlock extends StatefulWidget {
  const _TimerBlock({required this.vm});

  final SpeedTapViewModel vm;

  @override
  State<_TimerBlock> createState() => _TimerBlockState();
}

class _TimerBlockState extends State<_TimerBlock> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => setState(() {}));

  bool get _running => widget.vm.phase == SpeedTapPhase.playing && widget.vm.done < SpeedTapViewModel.count;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_TimerBlock old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_running && !_ticker.isActive) {
      _ticker.start();
    } else if (!_running && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final penalty = widget.vm.flashWrong != null;
    final time = SpeedTapFormat.duration(widget.vm.elapsed, l.localeName);
    final fade = context.reduceMotion ? Duration.zero : const Duration(milliseconds: 140);
    return Semantics(
      label: l.gameFrameStatTime,
      value: l.gameTapSeconds(time),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.gameFrameStatTime,
            style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                // Sayaç zaten büyük: sistem yazı ölçeği onu kartın dışına taşırmasın.
                Text(
                  time,
                  textScaler: TextScaler.noScaling,
                  style: AppTypography.number(44, color: penalty ? p.errorText : p.ink, height: 1.05),
                ),
                const SizedBox(width: 4),
                Text(
                  l.gameTapSecondsUnit,
                  style: AppTypography.body(16, weight: FontWeight.w800, color: p.mut),
                ),
                const SizedBox(width: 10),
                AnimatedOpacity(
                  opacity: penalty ? 1 : 0,
                  duration: fade,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: p.errorSoft, borderRadius: BorderRadius.circular(AppRadii.pill)),
                    child: Text(l.gameTapPenalty, style: AppTypography.number(14, color: p.errorText)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Sarı rozet: dokunulacak sayı (geri sayımda boş).
class _NextBadge extends StatelessWidget {
  const _NextBadge({required this.next});

  final int? next;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final n = next;
    return Semantics(
      label: n == null ? l.gameTapNext : l.gameTapNextValue(n),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l.gameTapNext,
            maxLines: 1,
            style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
          ),
          const SizedBox(height: 4),
          Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.cta,
              borderRadius: BorderRadius.circular(AppRadii.md),
              boxShadow: [
                BoxShadow(color: p.ctaShadow.withValues(alpha: .35), blurRadius: 12, offset: const Offset(0, 4)),
              ],
            ),
            child: Text(
              n == null ? '' : '$n',
              textScaler: TextScaler.noScaling,
              style: AppTypography.number(30, color: p.onCta, height: 1),
            ),
          ),
        ],
      ),
    );
  }
}
