import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../../card_qr/widgets/scan_camera.dart';

/// "QR okut": uygulamanın kendi okuyucusu (`gkcocuk:1:…` bir URL değildir; sistem kamerası açamaz). Her okunan metin
/// [onScanned]'e gider; true dönerse sayfa kapanır, false ise (başka bir QR) açık kalır ve [ignored] true olunca ipucu
/// gösterilir ([changes] değişince yeniden okunur).
class ChildQrScanView extends StatefulWidget {
  const ChildQrScanView({super.key, required this.onScanned, required this.ignored, required this.changes});

  final bool Function(String? raw) onScanned;

  /// Son okunan QR yok sayıldı mı.
  final bool Function() ignored;
  final Listenable changes;

  @override
  State<ChildQrScanView> createState() => _ChildQrScanViewState();
}

class _ChildQrScanViewState extends State<ChildQrScanView> {
  final _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  bool _closed = false;

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  void _detect(String? raw) {
    if (_closed || !widget.onScanned(raw)) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: p.night,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ScanCamera(controller: _camera, onDetect: _detect),
          Positioned(
            top: top + 4,
            left: 8,
            right: 8,
            child: Row(
              children: [
                AppIconButton(
                  icon: AppIcons.back,
                  semanticLabel: l.commonBack,
                  color: p.onNight,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(l.childSetupScanTitle, style: AppTypography.display(22, color: p.onNight)),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 32 + MediaQuery.paddingOf(context).bottom,
            child: ListenableBuilder(
              listenable: widget.changes,
              builder: (_, _) => Semantics(
                liveRegion: true,
                child: Text(
                  widget.ignored() ? l.childSetupScanIgnored : l.childSetupScanHelp,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(15, weight: FontWeight.w800, color: p.onNight),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
