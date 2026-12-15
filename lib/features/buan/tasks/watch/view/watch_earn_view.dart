import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../../../core/base/base_view.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/di/locator.dart';
import '../../../../../core/router/routes.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan_tasks/watch_video.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../../../../l10n/l10n.dart';
import '../../widgets/task_dates.dart';
import '../../widgets/ticking_countdown.dart';
import '../view_model/watch_earn_view_model.dart';
import '../widgets/up_next_list.dart';
import '../widgets/video_stage.dart';

/// E8 · İzle Kazan. Canlıda izleme görevi yoksa sayfa açık durmaz (geri döner ya da BU'AN'a gider; "Yakında" yok).
class WatchEarnView extends StatelessWidget {
  const WatchEarnView({super.key, this.taskId});

  /// `?gorev=<kod>`: listeden açılan izleme görevi (canlıda birden çok video görevi olabilir).
  final String? taskId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => WatchEarnViewModel(sl<WatchEarnRepository>(), taskId: taskId)..load(),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with WidgetsBindingObserver {
  late final WatchEarnViewModel _vm = context.read<WatchEarnViewModel>();
  YoutubePlayerController? _player;
  final _subs = <StreamSubscription<Object?>>[];
  bool _celebrate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vm.addListener(_onVm);
  }

  void _onVm() {
    if (!mounted) return;
    final c = _vm.completion;
    // Onaya düşen izlemede kutlama ve "+N" yok; yerinde "Onay bekliyor" şeridi.
    if (c != null && !c.pending && c.awarded > 0 && !_celebrate) {
      setState(() => _celebrate = true);
      showRewardToast(context, label: context.l10n.taskWatchToast, amount: c.awarded);
    }
    final e = _vm.error;
    if (e != null) {
      _vm.clearError();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessageOf(context, e))));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (!fg) _player?.pauseVideo();
    _vm.setForeground(fg);
  }

  void _toggle(WatchVideo v) {
    final c = _player;
    if (c == null) {
      final player = YoutubePlayerController(
        params: const YoutubePlayerParams(
          showControls: false,
          showFullscreenButton: false,
          enableKeyboard: false,
          pointerEvents: PointerEvents.none,
          strictRelatedVideos: true,
          showVideoAnnotations: false,
          interfaceLanguage: 'tr',
          captionLanguage: 'tr',
          videoStateUpdateInterval: 500,
        ),
      );
      _subs
        ..add(
          player.videoStateStream.listen((s) {
            final back = _vm.onPosition(s.position.inMilliseconds / 1000);
            if (back != null) player.seekTo(seconds: back, allowSeekAhead: true);
          }),
        )
        ..add(player.stream.listen((value) => _vm.setPlaying(value.playerState == PlayerState.playing)));
      player.loadVideoById(videoId: v.youtubeId, startSeconds: _vm.watchedSec);
      setState(() => _player = player);
      return;
    }
    _vm.playing ? c.pauseVideo() : c.playVideo();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.removeListener(_onVm);
    for (final s in _subs) {
      s.cancel();
    }
    _player?.close();
    super.dispose();
  }

  /// Sıradaki video aynı ekranda açılır (geri tuşu görev listesine döner).
  void _openNext(UpcomingVideo next) => context.pushReplacement(Routes.watchEarnFor(next.id));

  @override
  Widget build(BuildContext context) {
    // Oynatıcı yarım saniyede bir konum bildirir ve VM her seferinde uyarır: sayfa (başlık, sıradaki videolar, kutlama)
    // yalnız yükleme durumu değişince kurulur; konumu, oynatmayı ve ilerlemeyi yalnız video alanı ve ilerleme kartı dinler.
    final vm = context.read<WatchEarnViewModel>();
    final unavailable = context.select<WatchEarnViewModel, bool>((m) => m.unavailable);
    final state = context.select<WatchEarnViewModel, ViewState<WatchVideo>>((m) => m.state);
    final l = context.l10n;
    return LeaveWhenUnavailable(
      unavailable: unavailable,
      fallback: Routes.buan,
      child: Scaffold(
        body: Stack(
          children: [
            ViewStateBuilder<WatchVideo>(
              state: state,
              onRetry: vm.load,
              skeleton: (_) => const _Skeleton(),
              builder: (context, v, {required offline}) => ListView(
                padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
                children: [
                  AppBackHeader(
                    title: l.taskWatchTitle,
                    trailing: [BuanPointsBadge(points: v.reward, minWidth: 80, height: 32)],
                  ),
                  if (offline) const OfflineBanner(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    child: Selector<WatchEarnViewModel, (bool, double)>(
                      selector: (_, m) => (m.playing, m.positionSec),
                      builder: (_, s, _) => VideoStage(
                        controller: _player,
                        playing: s.$1,
                        positionSec: s.$2,
                        durationSec: v.durationSec,
                        onToggle: () => _toggle(v),
                      ),
                    ),
                  ),
                  _Info(source: v.source, title: v.title),
                  Consumer<WatchEarnViewModel>(
                    builder: (context, vm, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 0), child: _progressCard(l, vm, v)),
                        if (vm.completion case final c?)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                            child: c.pending
                                ? WatchPendingBanner(title: l.taskWatchPendingTitle, body: l.taskWatchPendingBody)
                                : WatchDoneBanner(label: l.taskWatchDoneBanner, amount: c.awarded),
                          ),
                      ],
                    ),
                  ),
                  if (v.upNext.isNotEmpty) UpNextList(items: v.upNext, onOpen: _openNext),
                ],
              ),
            ),
            Positioned.fill(child: CelebrationOverlay(play: _celebrate, coins: true)),
          ],
        ),
      ),
    );
  }

  /// İlerleme kartı. Sunucunun en erken anı bekleniyorsa mesaj saniyede bir geri sayar ("N sn sonra tamamlanır");
  /// ekran okuyucu bunu bir kez duyar.
  Widget _progressCard(AppLocalizations l, WatchEarnViewModel vm, WatchVideo v) {
    WatchProgressCard card(String message, {String? semantics}) => WatchProgressCard(
      progress: vm.progress,
      reached: vm.thresholdReached || vm.done,
      message: message,
      rule: _rule(l, vm, v),
      locked: vm.ageLocked,
      semanticsMessage: semantics,
    );
    final at = vm.completesAt;
    if (at == null || vm.done) return card(_message(l, vm, v));
    int left() => (at.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, 1 << 20);
    final first = l.taskWatchCompletesIn(left());
    return TickingCountdown(deadline: at, builder: (_, _) => card(l.taskWatchCompletesIn(left()), semantics: first));
  }

  String _message(AppLocalizations l, WatchEarnViewModel vm, WatchVideo v) {
    if (vm.ageLocked) return l.taskWatchAgeLocked;
    if (vm.done && vm.completion == null) return vm.pendingApproval ? l.taskWatchAlreadyPending : l.taskWatchAlreadyDone;
    if (vm.completion?.pending ?? false) return l.taskWatchPendingTitle;
    return vm.thresholdReached || vm.done ? l.taskWatchWon : l.taskWatchKeepGoing;
  }

  String _rule(AppLocalizations l, WatchEarnViewModel vm, WatchVideo v) {
    if (vm.ageLocked) return l.taskWatchAgeRule;
    final next = vm.completion?.nextAvailableAt ?? v.nextAvailableAt;
    if (vm.done && next != null) return l.taskWatchNextIn(daysUntil(next));
    return l.taskWatchRule((vm.completeRatio * 100).round());
  }
}

/// Video alanının altındaki kaynak + başlık.
class _Info extends StatelessWidget {
  const _Info({required this.source, required this.title});

  final String source, title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (source.isNotEmpty)
            Text(
              trUpper(source),
              style: AppTypography.body(12, weight: FontWeight.w900, color: p.mut).copyWith(letterSpacing: .5),
            ),
          const SizedBox(height: 6),
          Semantics(
            header: true,
            child: Text(title, style: AppTypography.display(22, height: 1.15, color: p.ink)),
          ),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
    child: ListView(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 64, 20, 0),
      children: const [
        AspectRatio(aspectRatio: 353 / 199, child: SkeletonBox(radius: 24)),
        SizedBox(height: 16),
        SkeletonBox(width: 160, height: 12),
        SizedBox(height: 8),
        SkeletonBox(height: 24),
        SizedBox(height: 16),
        SkeletonBox(height: 108, radius: 22),
      ],
    ),
  );
}
