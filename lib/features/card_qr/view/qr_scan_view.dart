import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/card_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';
import '../../../l10n/l10n.dart';
import '../../opportunities/widgets/counter_use_sheet.dart';
import '../utils/geo.dart';
import '../view_model/qr_scan_view_model.dart';
import '../widgets/card_icons.dart';
import '../widgets/scan_camera.dart';
import '../widgets/scan_result_sheet.dart';
import '../widgets/scan_viewfinder.dart';

/// D2 · QR Okut Kazan (tam ekran, `/qr-okut`).
class QrScanView extends StatelessWidget {
  const QrScanView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => QrScanViewModel(
      sl<CardRepository>(),
      locate: ApiConfig.isLive ? currentGeoRequesting : currentGeoIfPermitted,
      opportunities: sl<OpportunityRepository>(),
      siteUrl: ApiConfig.liveSiteUrl,
      onFirmInvite: (code) => context.pushReplacement(Routes.firmInviteWithCode(code)),
      childAccess: () => ChildAccessScope.read(context),
    ),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  /// Mock modunda vizöre dokunmak bu demo jetonuyla taramayı simüle eder.
  static const _demoToken = 'GKQR.plc-asik-veysel-gm.demo';

  final _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  late final QrScanViewModel _vm = context.read<QrScanViewModel>();

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onPhase);
  }

  /// Kod okununca (gönderim, sonuç ya da hata sayfası) kamera ve ML Kit analizi durur: kareler zaten yok sayılıyordu,
  /// ama kamera, çözümleme ve konum + ağ isteği aynı anda işlemciyi paylaşıyordu. Yeniden okutma kamerayı
  /// [_scanAgain] başlatır.
  void _onPhase() {
    if (_vm.phase == ScanPhase.scanning || (kIsWeb && ApiConfig.useMock)) return;
    unawaited(_camera.pause().catchError((Object _) {}));
  }

  @override
  void dispose() {
    _vm.removeListener(_onPhase);
    _camera.dispose();
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    final vm = context.read<QrScanViewModel>();
    try {
      await _camera.toggleTorch();
      vm.setTorch(!vm.torch);
    } on Object {
      vm.setTorch(false);
    }
  }

  Future<void> _fromGallery() async {
    final vm = context.read<QrScanViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final noQr = context.l10n.cardScanNoQr;
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final capture = await _camera.analyzeImage(file.path);
      final code = capture?.barcodes.firstOrNull?.rawValue;
      if (code == null) {
        messenger.showSnackBar(SnackBar(content: Text(noQr)));
        return;
      }
      await vm.onCode(code);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(noQr)));
    }
  }

  /// "Yeniden okut": Android'de kamera (`noDuplicates`) son okunan kodu hatırlar ve aynı QR'ı bir daha bildirmez
  /// (ör. konum açıldıktan sonra aynı tabela). Durdurup başlatmak bu hafızayı sıfırlar.
  Future<void> _scanAgain() async {
    context.read<QrScanViewModel>().reset();
    if (kIsWeb && ApiConfig.useMock) return; // kamera yok, demo zemini
    try {
      await _camera.stop();
      await _camera.start();
    } on Object {
      // kamera açılamazsa ScanCamera'nın hata zemini görünür
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.card);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<QrScanViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final padding = MediaQuery.paddingOf(context);
    // Kamera görüntüsü açık renkli olabilir: yazılar ve düğmeler koyu, neredeyse opak zemin üstünde (WCAG 1.4.3, 1.4.11).
    final glass = p.night.withValues(alpha: .75);
    final demo = ApiConfig.useMock;
    // Sonuç / hata sayfası ya da gönderim açıkken arkadaki düğmelere ekran okuyucu ve klavye ulaşmaz (WCAG 2.4.3).
    final covered = vm.phase == ScanPhase.submitting ||
        (vm.phase == ScanPhase.success && (vm.counterUse != null || vm.result != null)) ||
        (vm.phase == ScanPhase.failure && vm.error != null);
    final r = vm.result;
    final hintMax = math.max(0.0, MediaQuery.sizeOf(context).height - padding.top - 64 - padding.bottom - 88 - 30 - 120);
    return Scaffold(
      backgroundColor: p.night,
      body: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              excluding: covered,
              child: ExcludeFocus(
                excluding: covered,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: kIsWeb && demo ? const ScanBackdrop() : ScanCamera(controller: _camera, onDetect: vm.onCode),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(child: ColoredBox(color: p.night.withValues(alpha: .45))),
                    ),
                    Positioned(
                      top: padding.top + 8,
                      left: 12,
                      right: 12,
                      child: Row(
                        children: [
                          AppIconButton(icon: AppIcons.close, semanticLabel: l.commonClose, size: 48, background: glass, color: p.paper, onPressed: _close),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Center(
                              child: _Pill(
                                color: glass,
                                child: Semantics(
                                  header: true,
                                  child: UnbrokenText(
                                    l.cardScanTitle,
                                    textAlign: TextAlign.center,
                                    style: AppTypography.display(20, color: p.onNight),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Açık / kapalı durumu düğmenin kendisinde (WCAG 4.1.2).
                          AppIconButton(
                            icon: CardIcons.torch,
                            semanticLabel: l.cardTorch,
                            size: 48,
                            toggled: vm.torch,
                            background: vm.torch ? p.cta : glass,
                            color: vm.torch ? p.onTile : p.paper,
                            onPressed: _toggleTorch,
                          ),
                        ],
                      ),
                    ),
                    // Vizör ve açıklama üst çubukla alt düğmelerin arasında kalır (ortanın biraz üstünde).
                    // Küçük ekranda / büyük yazıda yer yetmezse metin değil vizör küçülür.
                    Positioned.fill(
                      child: CustomSingleChildLayout(
                        delegate: _BetweenBars(top: padding.top + 64, bottom: padding.bottom + 88),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: LayoutBuilder(
                                builder: (context, c) => ScanViewfinder(
                                  size: math.min(260.0, math.min(c.maxWidth, c.maxHeight)),
                                  semanticLabel: demo ? l.cardViewfinderDemo : l.cardViewfinder,
                                  onTap: demo ? () => vm.onCode(_demoToken) : null,
                                ),
                              ),
                            ),
                            const SizedBox(height: 30),
                            // Büyük yazıda açıklama vizörü tümden itmesin: vizöre en az 120 px kalır, açıklama gerekirse kayar
                            // (WCAG 1.4.4, 1.4.10).
                            ConstrainedBox(
                              constraints: BoxConstraints(maxHeight: hintMax),
                              child: SingleChildScrollView(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                  child: _Pill(
                                    color: glass,
                                    radius: 20,
                                    child: Column(
                                      children: [
                                        Text(
                                          l.cardScanHint,
                                          textAlign: TextAlign.center,
                                          style: AppTypography.body(18, weight: FontWeight.w900, color: p.onNight),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          l.cardScanDesc,
                                          textAlign: TextAlign.center,
                                          style: AppTypography.body(14, weight: FontWeight.w600, color: p.onNight),
                                        ),
                                        if (demo) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            l.cardScanDemoHint,
                                            textAlign: TextAlign.center,
                                            style: AppTypography.body(12, weight: FontWeight.w800, color: p.glow),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: padding.bottom + 24,
                      child: Row(
                        children: [
                          Expanded(
                            child: _GlassButton(label: l.offlineShowCard, icon: CardIcons.qrSmall, onTap: () => context.go(Routes.card)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _GlassButton(label: l.cardFromGallery, icon: CardIcons.gallery, onTap: _fromGallery),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (vm.phase == ScanPhase.submitting)
            Positioned.fill(
              child: ColoredBox(
                color: p.night.withValues(alpha: .4),
                child: Center(
                  child: CircularProgressIndicator(color: p.glow, semanticsLabel: l.cardScanSending),
                ),
              ),
            ),
          // Sayfanın adı başlıktır: açılınca ekran okuyucu onu söyler (BU'AN yoksa da) (WCAG 4.1.3).
          if (vm.phase == ScanPhase.success && vm.counterUse != null)
            Positioned.fill(
              child: ScanSheetFrame(
                coins: vm.counterUse!.buanReward != null,
                label: l.oppCounterUsedTitle(vm.counterUse!.title),
                child: CounterUseContent(use: vm.counterUse!, onDone: _close),
              ),
            ),
          if (vm.phase == ScanPhase.success && r != null)
            Positioned.fill(
              child: ScanSheetFrame(
                coins: true,
                label: r.headline ?? l.cardScanSuccessTitle(r.placeName),
                child: ScanSuccessContent(result: r, onDone: () => context.go(Routes.buan)),
              ),
            ),
          if (vm.phase == ScanPhase.failure && vm.error != null)
            Positioned.fill(
              child: ScanSheetFrame(
                label: l.cardScanFailTitle,
                child: ScanFailureContent(
                  error: vm.error!,
                  geoIssue: vm.geoIssue,
                  onRetry: vm.retry,
                  onScanAgain: _scanAgain,
                  onSettings: switch (vm.geoIssue) {
                    final issue? => () => openGeoSettings(issue),
                    null => null,
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Çocuğu tasarımdaki yere, ekranın ortasının biraz üstüne (`Alignment(0, -.2)`) koyar; yüksekliğini üst ve alt
/// boşluklar arasındaki alanla sınırlar ve konumu o alanın içine kıstırır.
class _BetweenBars extends SingleChildLayoutDelegate {
  const _BetweenBars({required this.top, required this.bottom});

  final double top, bottom;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth, maxHeight: math.max(0.0, constraints.maxHeight - top - bottom));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final y = (size.height - childSize.height) / 2 * .8;
    return Offset((size.width - childSize.width) / 2, y.clamp(top, math.max(top, size.height - bottom - childSize.height)));
  }

  @override
  bool shouldRelayout(_BetweenBars oldDelegate) => oldDelegate.top != top || oldDelegate.bottom != bottom;
}

/// Kamera görüntüsünün üstündeki yazı için koyu zemin: görüntü ne kadar açık olursa olsun yazı okunur (WCAG 1.4.3).
class _Pill extends StatelessWidget {
  const _Pill({required this.color, required this.child, this.radius = 24});

  final Color color;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), child: child),
  );
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.label, required this.icon, required this.onTap});

  final String label, icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(28),
      // Kamera üstünde koyu cam düğme: örtü açık renkte ki basış görünsün.
      overlayColor: p.paper,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: DecoratedBox(
          // Açık kamera görüntüsünde de beyaz yazı okunsun: koyu, neredeyse opak cam (WCAG 1.4.3).
          decoration: BoxDecoration(color: p.night.withValues(alpha: .75), borderRadius: BorderRadius.circular(28)),
          child: SizedBox(
            height: 56,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(icon, size: 20, color: p.paper),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.buttonM.copyWith(color: p.paper),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
