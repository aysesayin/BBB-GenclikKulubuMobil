import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/di/locator.dart';
import '../../../core/router/navigator_keys.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/a11y.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/app_repository.dart';
import '../../../data/repositories/home_repository.dart';
import '../../../l10n/l10n.dart';
import '../../home/home_links.dart';
import '../view_model/splash_view_model.dart';
import '../widgets/splash_scene.dart';

/// A1 · Animasyonlu açılış (2,2 sn, tek seferlik). Dokununca animasyon atlanır.
/// Hareketi azalt → son kare + 400 ms fade. Bakım / zorunlu güncellemede ileri geçilmez.
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => SplashViewModel(
          sl<SessionController>(),
          sl<AppRepository>(),
          prefetchHome: sl.isRegistered<HomeRepository>() ? sl<HomeRepository>().prefetch : null,
        )..start(),
        child: const _Body(),
      );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final SplashViewModel _vm = context.read<SplashViewModel>();
  bool _reduce = false, _started = false, _navigated = false;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_maybeGo);
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _maybeGo();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduce = context.reduceMotion;
    if (_reduce) {
      _c.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeGo());
    } else {
      Haptics.light();
      _c.forward();
    }
  }

  void _skip() {
    if (_c.isAnimating) _c.value = 1;
  }

  void _maybeGo() {
    final dest = _vm.destination;
    if (_navigated || !mounted || _vm.phase != SplashPhase.ready || dest == null || _c.value < 1) return;
    _navigated = true;
    context.go(dest);
    // Uygulama kapalıyken dokunulan bildirim: Keşfet açıldıktan sonra ilgili ekran üstüne açılır.
    if (dest == Routes.home) unawaited(_openLaunchPush());
  }

  Future<void> _openLaunchPush() async {
    final route = await pushService().takeLaunchRoute();
    final context = rootNavigatorKey.currentContext;
    if (route == null || context == null || !context.mounted) return;
    openRoute(context, route);
  }

  @override
  void dispose() {
    _vm.removeListener(_maybeGo);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phase = context.select<SplashViewModel, SplashPhase>((v) => v.phase);
    return Scaffold(
      backgroundColor: p.bg,
      body: switch (phase) {
        SplashPhase.maintenance => const _Maintenance(),
        SplashPhase.updateRequired => const _UpdateRequired(),
        SplashPhase.updateAvailable => const _UpdateAvailable(),
        // Atlama klavyede de çalışır (Sekme + Enter / Boşluk) (WCAG 2.1.1).
        SplashPhase.loading || SplashPhase.ready => Pressable(
            onTap: _skip,
            semanticLabel: context.l10n.onbSplashSkip,
            scale: PressScale.none,
            overlay: false,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: _reduce ? 0 : 1, end: 1),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOut,
              builder: (_, o, child) => Opacity(opacity: o, child: child),
              child: SizedBox.expand(child: SplashScene(t: _c)),
            ),
          ),
      },
    );
  }
}

class _Maintenance extends StatelessWidget {
  const _Maintenance();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<SplashViewModel>();
    return _Notice(
      mood: MascotMood.sleepy,
      title: l.onbMaintenanceTitle,
      message: vm.maintenanceMessage ?? l.errorMaintenance,
      action: AppButton(label: l.commonRetry, busy: vm.phase == SplashPhase.loading, onPressed: vm.start),
    );
  }
}

/// Zorunlu güncelleme: kurulu sürüm en düşük sürümün altında. Mağaza adresi varsa "Güncelle" onu dış uygulamada
/// açar; yoksa yalnız mesaj. İleri geçiş yok.
class _UpdateRequired extends StatelessWidget {
  const _UpdateRequired();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final storeUrl = context.select<SplashViewModel, String>((v) => v.storeUrl);
    return _Notice(
      mood: MascotMood.happy,
      title: l.onbUpdateTitle,
      message: l.onbUpdateMessage,
      action: storeUrl.isEmpty ? null : AppButton(label: l.onbUpdateCta, onPressed: () => _openStore(context, storeUrl)),
    );
  }

  static Future<void> _openStore(BuildContext context, String url) async {
    final failed = context.l10n.onbUpdateOpenFailed;
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on Object {
      ok = false;
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failed)));
    }
  }
}

/// Zorunlu olmayan güncelleme: mağazada daha yeni sürüm var (`sonSurum`). "Güncelle" mağazayı açar, "Daha sonra"
/// uygulamaya devam eder; her sürüm için yalnız ilk açılışta gösterilir.
class _UpdateAvailable extends StatelessWidget {
  const _UpdateAvailable();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.read<SplashViewModel>();
    final storeUrl = context.select<SplashViewModel, String>((v) => v.storeUrl);
    return _Notice(
      mood: MascotMood.happy,
      title: l.onbUpdateTitle,
      message: l.onbUpdateOptionalMessage,
      action: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (storeUrl.isNotEmpty) ...[
            AppButton(label: l.onbUpdateCta, onPressed: () => _UpdateRequired._openStore(context, storeUrl)),
            const SizedBox(height: 12),
          ],
          AppButton.outline(label: l.onbUpdateLater, onPressed: vm.continueWithoutUpdate),
        ],
      ),
    );
  }
}

/// Bakım / zorunlu güncelleme ortak düzeni: maskot + başlık + mesaj (+ eylem). Sığarsa ortada durur, büyük yazı
/// boyutunda sığmazsa kayar (eylem her zaman erişilebilir kalır).
class _Notice extends StatefulWidget {
  const _Notice({required this.mood, required this.title, required this.message, this.action});

  final MascotMood mood;
  final String title;
  final String message;
  final Widget? action;

  @override
  State<_Notice> createState() => _NoticeState();
}

class _NoticeState extends State<_Notice> {
  @override
  void initState() {
    super.initState();
    // Açılış ekranı bakım / güncelleme uyarısına döndüğünde ekran okuyucu söyler (WCAG 4.1.3).
    WidgetsBinding.instance.addPostFrameCallback((_) => context.announce('${widget.title}. ${widget.message}'));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (mood, title, message, action) = (widget.mood, widget.title, widget.message, widget.action);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 230,
                child: Stack(
                  alignment: Alignment.center,
                  children: [Blob(shape: BlobShape.f, color: p.mint, width: 280), Mascot(mood: mood, size: 180, motion: MascotMotion.float)],
                ),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                namesRoute: true,
                child: Text(title, textAlign: TextAlign.center, style: AppTypography.display(28, color: p.ink)),
              ),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center, style: AppTypography.body(15, color: p.mut, height: 1.4)),
              if (action case final action?) ...[const SizedBox(height: 32), action],
            ],
          ),
        ),
      ),
    );
  }
}
