import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../../core/base/base_view.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/di/locator.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan_tasks/daily_spin.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../../../../l10n/l10n.dart';
import '../../widgets/ticking_countdown.dart';
import '../view_model/daily_spin_view_model.dart';
import '../widgets/shake_panel.dart';
import '../widgets/spin_parts.dart';
import '../widgets/spin_wheel.dart';

/// E7 · Günlük Şans (çark / salla).
class DailySpinView extends StatelessWidget {
  const DailySpinView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => DailySpinViewModel(sl<DailySpinRepository>())..load(), child: const _Body());
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final DailySpinViewModel _vm = context.read<DailySpinViewModel>();

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onChange);
  }

  void _onChange() {
    final e = _vm.error;
    if (e == null || !mounted) return;
    _vm.clearError();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessageOf(context, e))));
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<DailySpinViewModel>();
    final available = vm.status?.available ?? false;
    final won = vm.revealed;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: p.night,
        body: Stack(
          children: [
            // Zemin: üstte hafif mor, aşağı doğru gece rengi; ortada çarkın arkasında yumuşak ışık.
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.lerp(p.night, p.buanFill, .38)!, p.night, p.night],
                    stops: const [0, .55, 1],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -.15),
                    radius: .75,
                    colors: [p.buanFill.withValues(alpha: .28), p.buanFill.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            // Kazanç penceresi açıkken alttaki sayfa ekran okuyucuya ve klavyeye kapalı (WCAG 2.4.3).
            ExcludeSemantics(
              excluding: won != null,
              child: ExcludeFocus(
                excluding: won != null,
                child: Column(
                  children: [
                    AppBackHeader(title: l.taskSpinTitle, color: p.onNight),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                      child: SpinModeTabs(
                        labels: [l.taskSpinTabWheel, l.taskSpinTabShake],
                        index: vm.mode.index,
                        onChanged: (i) => vm.setMode(SpinMode.values[i]),
                      ),
                    ),
                    if (vm.status != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: SpinChanceChip(label: available ? l.taskSpinChanceToday : l.taskSpinChanceUsed, active: available),
                      ),
                    Expanded(child: _state(context, vm)),
                  ],
                ),
              ),
            ),
            if (won != null) SpinWinDialog(amount: won.amount, onClose: vm.dismissResult),
            Positioned.fill(child: CelebrationOverlay(play: won != null && won.amount > 0)),
          ],
        ),
      ),
    );
  }

  Widget _state(BuildContext context, DailySpinViewModel vm) {
    final s = vm.state;
    if (s is ViewError<DailySpinStatus> && s.cached == null) {
      // Gece zemininde okunur olsun diye hata görünümü koyu temayla çizilir.
      return Theme(
        data: AppTheme.dark,
        child: ErrorStateView(error: s.error, onRetry: vm.load),
      );
    }
    return ViewStateBuilder<DailySpinStatus>(
      state: s,
      onRetry: vm.load,
      skeleton: (_) => const Shimmer(child: Center(child: SkeletonBox(width: 300, height: 300, circle: true))),
      builder: (context, data, {required offline}) => vm.mode == SpinMode.shake && data.available && vm.pendingResult == null
          ? ShakePanel(enabled: vm.canSpin, onShake: vm.spin)
          : _WheelBody(vm: vm, data: data),
    );
  }
}

class _WheelBody extends StatelessWidget {
  const _WheelBody({required this.vm, required this.data});

  final DailySpinViewModel vm;
  final DailySpinStatus data;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locked = !data.available && !vm.spinning;
    final next = data.nextSpinAt;
    final soft = AppTypography.body(14, color: p.onNight.withValues(alpha: .75), height: 1.35);
    final amounts = [for (final s in data.slices) s.amount];
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 8),
            child: SpinWheel(
              slices: data.slices,
              targetIndex: vm.pendingResult?.sliceIndex,
              onEnd: vm.onSpinAnimationEnd,
              // Dilimlerdeki ödüller de okunur (WCAG 1.1.1).
              semanticLabel: amounts.isEmpty ? l.taskSpinWheelSemantics : l.a11yBuanSpinWheel(amounts.map(Fmt.number).join(', ')),
              dimmed: locked,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 32 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            children: [
              SpinInfoPanel(
                child: !locked
                    ? Row(
                        children: [
                          AppIcon(AppIcons.sparkle, size: 20, color: p.cta, fill: p.cta),
                          const SizedBox(width: 10),
                          Expanded(child: Text(l.taskSpinDailyNote, style: soft)),
                          if (amounts.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            BuanPointsBadge.text(
                              '${Fmt.number(amounts.reduce(math.min))}–${Fmt.number(amounts.reduce(math.max))}',
                              height: 28,
                              background: p.cta.withValues(alpha: .16),
                              foreground: p.cta,
                            ),
                          ],
                        ],
                      )
                    : Column(
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              l.taskSpinLockedTitle,
                              textAlign: TextAlign.center,
                              style: AppTypography.display(18, color: p.onNight),
                            ),
                          ),
                          if (data.lastAmount case final a? when a > 0) ...[
                            const SizedBox(height: 4),
                            Text(l.taskSpinLockedWon(l.buanAmount(Fmt.signed(a))), textAlign: TextAlign.center, style: soft),
                          ],
                          if (next != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(color: p.glow.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppIcon(AppIcons.clock, size: 16, color: p.glow),
                                  const SizedBox(width: 8),
                                  // Büyük yazıda dar kalırsa alt satıra iner, taşmaz.
                                  Flexible(
                                    child: TickingCountdown(
                                      deadline: next,
                                      onFinished: vm.load,
                                      builder: (_, hms) => Text(l.taskSpinNextIn(hms), style: AppTypography.number(14, color: p.glow)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 14),
              AppButton(
                label: vm.spinning ? l.taskSpinSpinning : l.taskSpinCta,
                busy: vm.spinning && vm.pendingResult == null,
                onPressed: vm.canSpin ? vm.spin : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
