import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/firm_repository.dart';
import '../../../l10n/l10n.dart';
import '../../card_qr/utils/keep_awake.dart';
import '../../opportunities/widgets/ticket_parts.dart';
import '../view_model/firm_qr_view_model.dart';

/// Kasada gösterilen tam ekran QR (`/firma/{firma}/qr/{fırsat}`): koyu zemin, parlaklık %100 ve ekran açık, altında
/// 6 haneli kısa kod ve yenileme sayacı. QR sunucunun verdiği sürede kendiliğinden yenilenir.
class FirmQrView extends StatelessWidget {
  const FirmQrView({super.key, required this.firmId, required this.offerId, this.title});

  final String firmId, offerId;

  /// Fırsat başlığı (panelden gelir; derin bağlantıda yok).
  final String? title;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => FirmQrViewModel(sl<FirmRepository>(), firmId: firmId, offerId: offerId)..start(),
    child: _Body(title: title),
  );
}

/// "482913" → "482 913" (okunması kolay).
String formatFirmShortCode(String code) => code.length == 6 ? '${code.substring(0, 3)} ${code.substring(3)}' : code;

class _Body extends StatefulWidget {
  const _Body({this.title});

  final String? title;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with WidgetsBindingObserver {
  final _awake = KeepAwake();
  late final FirmQrViewModel _vm = context.read<FirmQrViewModel>();

  // Kodlanmış QR içerik başına bir kez üretilir; ekran yeniden kurulsa da aynı içerik yeniden kodlanmaz.
  String? _qrData;
  QrCode? _qrCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_awake.enable());
  }

  // Ön planda değilken sayaç ve QR yenileme istekleri durur; dönünce süre dolduysa hemen yenilenir.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => _vm.setActive(s == AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_awake.disable());
    super.dispose();
  }

  /// Hata düzeltme düzeyi QrImageView'ün varsayılanı (L), görünüm aynı kalsın. Geçersiz içerikte null.
  QrCode? _encode(String data) {
    if (data != _qrData) {
      _qrData = data;
      _qrCode = QrValidator.validate(data: data, errorCorrectionLevel: QrErrorCorrectLevel.L).qrCode;
    }
    return _qrCode;
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.firmPanel);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Ekran yalnız durum değişince (yükleme, yeni QR, hata) kurulur; saniyelik tik yalnız [_Countdown]'u yeniler.
    final state = context.select((FirmQrViewModel vm) => vm.state);
    final p = context.palette;
    final l = context.l10n;
    final qr = state.dataOrNull;
    final error = switch (state) {
      ViewError(:final error) => error,
      _ => null,
    };
    final code = qr == null ? null : _encode(qr.content);
    final title = widget.title;
    return Scaffold(
      backgroundColor: p.onTile,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final size = math.min(viewport.maxWidth - 80, 320.0);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Column(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title ?? l.frmQrTitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.display(24, color: p.paper),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l.frmQrHint,
                    textAlign: TextAlign.center,
                    style: AppTypography.body(14, weight: FontWeight.w800, color: p.paper.withValues(alpha: .75)),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(AppRadii.card)),
                    child: SizedBox.square(
                      dimension: size,
                      child: qr != null
                          ? Semantics(
                              label: l.frmQrSemantics(title ?? l.frmQrTitle),
                              image: true,
                              excludeSemantics: true,
                              // Ayrı katman: ekranın geri kalanı boyanınca QR yeniden çizilmez.
                              child: RepaintBoundary(
                                child: code != null
                                    ? QrImageView.withQr(
                                        qr: code,
                                        size: size,
                                        padding: EdgeInsets.zero,
                                        backgroundColor: p.paper,
                                        eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: p.onTile),
                                        dataModuleStyle: QrDataModuleStyle(
                                          dataModuleShape: QrDataModuleShape.square,
                                          color: p.onTile,
                                        ),
                                      )
                                    // QrImageView geçersiz içerikte de zemin renginde boş kutu çizerdi.
                                    : SizedBox.square(dimension: size),
                              ),
                            )
                          : Center(
                              child: error == null
                                  ? CircularProgressIndicator(color: p.onTile)
                                  // Göstergenin yerine gelen hata ekran okuyucuda da okunur (WCAG 4.1.3).
                                  : Semantics(
                                      liveRegion: true,
                                      child: Text(
                                        '${l.frmQrError}\n${errorMessageOf(context, error)}',
                                        textAlign: TextAlign.center,
                                        style: AppTypography.body(14, weight: FontWeight.w800, color: p.onTile),
                                      ),
                                    ),
                            ),
                    ),
                  ),
                  if (qr != null && qr.shortCode.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(l.frmQrShortCode, style: AppTypography.body(13, weight: FontWeight.w800, color: p.paper.withValues(alpha: .75))),
                    Semantics(
                      label: '${l.frmQrShortCode}: ${spellOut(qr.shortCode)}',
                      excludeSemantics: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(formatFirmShortCode(qr.shortCode), style: AppTypography.number(44, color: p.paper)),
                      ),
                    ),
                    Text(
                      l.frmQrShortCodeHint,
                      textAlign: TextAlign.center,
                      style: AppTypography.body(12, weight: FontWeight.w700, color: p.paper.withValues(alpha: .6)),
                    ),
                    const SizedBox(height: 14),
                    const _Countdown(),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 14),
                    AppButton.outline(label: l.commonRetry, onPressed: _vm.load),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    l.frmQrAwake,
                    style: AppTypography.body(12, weight: FontWeight.w700, color: p.paper.withValues(alpha: .6)),
                  ),
                  const SizedBox(height: 20),
                  AppButton(label: l.frmQrClose, variant: AppButtonVariant.cta, onPressed: _close),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Yenileme sayacı: saniyelik tikte yalnız bu satır yeniden kurulur (QR ve ekranın geri kalanı değil).
class _Countdown extends StatelessWidget {
  const _Countdown();

  @override
  Widget build(BuildContext context) {
    final (ring, left) = context.select((FirmQrViewModel vm) => (vm.ringValue, vm.secondsLeft));
    final p = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ProgressRing(value: ring, color: p.cta, size: 32, stroke: 4, track: p.paper.withValues(alpha: .2)),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            context.l10n.frmQrRefreshIn(left),
            style: AppTypography.body(14, weight: FontWeight.w800, color: p.paper),
          ),
        ),
      ],
    );
  }
}
