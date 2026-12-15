import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../theme/app_theme.dart';

/// Kare modüllü QR (kart, turnike, bilet). Veri değişmedikçe yeniden kodlanmaz: `QrImageView(data:)` her kurulumda
/// veriyi doğrulayıp sekiz maskeyi baştan dener; sayaçlı ya da eğimle kıpırdayan ekranda bu her saniye / her karede
/// olurdu. Kendi katmanında çizilir (sayaç, eğim ya da çevirme onu yeniden boyamaz).
///
/// Modül rengi `palette.onTile`; [background] verilmezse zemin saydam.
class CachedQr extends StatefulWidget {
  const CachedQr({super.key, required this.data, required this.size, this.background});

  final String data;
  final double size;
  final Color? background;

  @override
  State<CachedQr> createState() => _CachedQrState();
}

class _CachedQrState extends State<CachedQr> {
  /// `QrImageView(data:)` ile aynı ayarlar (sürüm otomatik, hata düzeltme L); kodlanamazsa (çok uzun) null.
  late QrCode? _code = _encode(widget.data);

  static QrCode? _encode(String data) => QrValidator.validate(data: data).qrCode;

  @override
  void didUpdateWidget(CachedQr old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _code = _encode(widget.data);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final eye = QrEyeStyle(eyeShape: QrEyeShape.square, color: p.onTile);
    final module = QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: p.onTile);
    final background = widget.background ?? Colors.transparent;
    final code = _code;
    // Kodlanamazsa eskisi gibi QrImageView'in kendi (boş) hata kutusu.
    return RepaintBoundary(
      child: code != null
          ? QrImageView.withQr(
              qr: code,
              size: widget.size,
              padding: EdgeInsets.zero,
              backgroundColor: background,
              eyeStyle: eye,
              dataModuleStyle: module,
            )
          : QrImageView(
              data: widget.data,
              size: widget.size,
              padding: EdgeInsets.zero,
              backgroundColor: background,
              eyeStyle: eye,
              dataModuleStyle: module,
            ),
    );
  }
}
