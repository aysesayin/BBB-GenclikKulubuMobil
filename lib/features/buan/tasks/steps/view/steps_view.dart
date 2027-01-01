import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../../../../core/base/base_view.dart';
import '../../../../../core/di/locator.dart';
import '../../../../../core/network/live_features.dart';
import '../../../../../core/router/routes.dart';
import '../../../../../core/session/child_access_controller.dart';
import '../../../../../core/session/session_controller.dart';
import '../../../../../core/storage/cache_store.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan_tasks/steps.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../../../../data/services/auth_service.dart';
import '../../../../../l10n/l10n.dart';
import '../../../../child_profile/child_sign_out_flow.dart';
import '../../../../profile/widgets/legal_links.dart';
import '../view_model/step_source.dart';
import '../view_model/steps_view_model.dart';
import '../widgets/steps_disclosure.dart';
import '../widgets/steps_parts.dart';
import '../widgets/steps_week_chart.dart';

/// E9 · Adım At.
class StepsView extends StatelessWidget {
  const StepsView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => StepsViewModel(
      sl<StepsRepository>(),
      sensor: LiveFeatures.on(LiveDomain.buan) ? HealthStepSensor(tracker: StepTracker.cache(sl<CacheStore>())) : const PedometerStepSensor(),
      tracker: StepTracker.cache(sl<CacheStore>()),
      mobileLoginOpen: () => sl<AuthService>().mobileLoginOpen(),
    )..start(),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final StepsViewModel _vm = context.read<StepsViewModel>();
  bool _celebrate = false;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onVm);
  }

  void _onVm() {
    if (!mounted) return;
    final award = _vm.takeAward();
    if (award > 0) {
      setState(() => _celebrate = true);
      showRewardToast(context, label: context.l10n.taskStepsToast, amount: award);
    }
    // Kanal reddi (oturum uygulamadan açılmamış) snackbar değil, sayfada kalıcı not ([_ChannelNotice]).
    if (_vm.error case final e?) {
      _vm.clearError();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessageOf(context, e))));
    }
  }

  /// Bilgilendirmede "Şimdi değil": izin istenmeden önceki sayfaya dönülür, onay saklanmaz.
  void _leave(BuildContext context) {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      context.go(Routes.buan);
    }
  }

  @override
  void dispose() {
    _vm.removeListener(_onVm);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final vm = context.watch<StepsViewModel>();
    // Canlıda mobil BU'AN panelde kapalıysa (`buan/mobil-durumu`) sayfa açık durmaz ("Yakında" yok).
    return LeaveWhenUnavailable(
      unavailable: vm.soon,
      fallback: Routes.buan,
      child: Scaffold(
        body: Stack(
          children: [
            // Üstten yumuşak yeşil degrade (eski blob yerine).
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 360,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [p.grnS, p.grnS.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            ViewStateBuilder<StepsSummary>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const Shimmer(child: Center(child: SkeletonBox(width: 250, height: 250, circle: true))),
              builder: (context, s, {required offline}) => vm.needsDisclosure
                  ? StepsDisclosure(
                      onAccept: vm.acceptDisclosure,
                      onDecline: () => _leave(context),
                      onPrivacy: () => showLegalSheet(context, LegalDoc.privacy),
                    )
                  : _Content(vm: vm, summary: s, offline: offline),
            ),
            Positioned.fill(child: CelebrationOverlay(play: _celebrate)),
          ],
        ),
      ),
    );
  }
}

/// A tasarımı: beyaz kartta hedef halkası + durum hapı + kaynak satırı, üçlü bilgi kutusu, haftalık grafik; altta
/// ödülün nasıl yazıldığı ve "Adımlarımı güncelle" (hedef tutup ödül alınmadıysa "750 BUAN'ı al").
class _Content extends StatelessWidget {
  const _Content({required this.vm, required this.summary, required this.offline});

  final StepsViewModel vm;
  final StepsSummary summary;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final sensorOff = vm.sensorState == StepSensorState.denied || vm.sensorState == StepSensorState.unavailable;
    final km = Fmt.number(double.parse(vm.distanceKm.toStringAsFixed(1)));
    // Önceki günler sunucudan ya da sağlık kaynağından gelmiyorsa haftalık kart çizilmez; sayı uydurulmaz.
    final week = vm.week;
    final days = [for (final d in week) (d.date, d.steps), (summary.date, vm.todaySteps)];
    final claimable = vm.reached && !vm.claimed;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              AppBackHeader(
                title: l.taskStepsTitle,
                trailing: [BuanPointsBadge(points: summary.reward, minWidth: 70, height: 32)],
              ),
              if (offline) const OfflineBanner(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: AppCard(
                  radius: AppRadii.xl,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  child: Column(
                    children: [
                      StepsGoalRing(steps: vm.todaySteps, goal: summary.goal, progress: vm.progress),
                      const SizedBox(height: 10),
                      StepsStatusPill(
                        label: vm.pendingApproval
                            ? l.taskStepsPendingApproval
                            : vm.claimed
                            ? l.taskStepsClaimed
                            : vm.reached
                            ? l.taskStepsGoalReached
                            : l.taskStepsRemaining(Fmt.number(vm.remaining)),
                        done: vm.reached,
                      ),
                      if (!sensorOff) ...[const SizedBox(height: 10), _SourceLine(vm: vm)],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: StepsMetricTile(icon: AppIcons.pin, iconColor: p.teal, value: l.taskStepsKm(km), label: l.taskStepsDistance),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StepsMetricTile(
                        icon: AppIcons.clock,
                        iconColor: p.warningText,
                        value: l.taskStepsMinutes(vm.activeMinutes),
                        label: l.taskStepsActiveTime,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StepsMetricTile(
                        icon: AppIcons.trophy,
                        iconColor: p.grnT,
                        value: l.taskStepsPercent((vm.progress * 100).floor()),
                        label: l.taskStepsGoalLabel,
                      ),
                    ),
                  ],
                ),
              ),
              if (vm.channelBlocked)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: _ChannelNotice(reloginHelps: vm.reloginHelps),
                ),
              if (sensorOff)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: StepsSensorNotice(
                    denied: vm.sensorState == StepSensorState.denied,
                    onSettings: kIsWeb ? null : openAppSettings,
                    onRetry: vm.retrySensor,
                  ),
                ),
              if (week.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  // Hedef gün: sunucu haftasında sunucunun haftalık hedefi; sağlık kaynağının haftasında (sunucu hedef
                  // vermez) çizilen gün sayısı ("7 günün 4'ünde hedefte").
                  child: StepsWeekChart(
                    days: days,
                    goal: summary.goal,
                    goalDays: vm.goalDays,
                    targetDays: vm.weekFromServer ? summary.weeklyTargetDays : days.length,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: AppIcon(AppIcons.info, size: 18, color: p.purT),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l.taskStepsRewardNote(Fmt.number(summary.goal), Fmt.number(summary.reward)),
                      style: AppTypography.body(12, color: p.mut, height: 1.35),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppButton(
                label: claimable ? l.taskStepsClaim(Fmt.number(summary.reward)) : l.taskStepsRefresh,
                busy: vm.syncing,
                onPressed: vm.syncing ? null : (claimable ? vm.claim : vm.updateSteps),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Sunucu adımı bu oturumla kabul etmiyor (oturum uygulamadan açılmamış). Uygulamadan giriş sunucuda açıksa "Giriş yap"
/// (çıkış → yeniden giriş puanı açar); kapalıysa düğme yok: yeniden giriş yine sitenin kanalına düşer, kişi döngüye girer.
class _ChannelNotice extends StatelessWidget {
  const _ChannelNotice({required this.reloginHelps});

  final bool reloginHelps;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return AppCard(
      color: p.yelS,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(AppIcons.info, size: 22, color: p.warningText, strokeWidth: 2.4),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reloginHelps ? l.taskStepsRelogin : l.taskStepsPointsPaused,
                  style: AppTypography.body(13, color: p.ink, height: 1.35),
                ),
                if (reloginHelps) ...[
                  const SizedBox(height: 10),
                  AppButton(
                    label: l.taskStepsReloginAction,
                    // Yeniden giriş merkezde şifre sorabilsin diye sunucu + pencere oturumu da kapanır.
                    // Veli bağlamış çocuk oturumu düz çıkışla kapanmaz: PIN/veli onayı ekranı (ChildSignOutFlow).
                    onPressed: () => ChildSignOutFlow.signOut(
                      context,
                      session: sl<SessionController>(),
                      access: ChildAccessScope.read(context),
                      afterSignOut: null, // korumalı sayfa: karşılama dönüş adresiyle açılır, giriş buraya döner
                    ),
                    variant: AppButtonVariant.outlineInk,
                    size: AppButtonSize.small,
                    expand: false,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Health Connect · 2 dk önce güncellendi": verinin nereden ve ne zaman okunduğu.
class _SourceLine extends StatelessWidget {
  const _SourceLine({required this.vm});

  final StepsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final source = !vm.healthSource
        ? l.taskStepsSourceDevice
        : defaultTargetPlatform == TargetPlatform.iOS
        ? l.taskStepsSourceApple
        : l.taskStepsSourceHealthConnect;
    final at = vm.readAt ?? vm.syncedAt;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AppIcon(AppIcons.refresh, size: 14, color: p.mut),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            at == null ? source : l.taskStepsSourceUpdated(source, _ago(l, at)),
            textAlign: TextAlign.center,
            style: AppTypography.body(12, color: p.mut),
          ),
        ),
      ],
    );
  }

  static String _ago(AppLocalizations l, DateTime at) {
    final m = DateTime.now().difference(at).inMinutes;
    return m < 1 ? l.taskStepsSyncedNow : l.taskStepsMinutesAgo(m);
  }
}
