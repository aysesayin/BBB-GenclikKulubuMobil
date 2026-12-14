import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../../../../data/services/live/live_document_uploader.dart';

/// Seçilen fotoğraf gönderime uygun değil: biçim çözülemedi ya da 10 MB'tan büyük.
enum PhotoProblem { format, tooLarge }

/// Gönderime hazır fotoğraf: yalnız JPEG, PNG ya da WebP (sunucu HEIC kabul etmez).
typedef PreparedPhoto = ({Uint8List bytes, String mime, String name});

/// Fotoğrafı gönderime hazırlar. `image_picker` `imageQuality` ile çoğu cihazda JPEG verir; yine de baytlardan tür
/// okunur: JPEG / PNG / WebP olduğu gibi kalır, başka bir biçim (ör. seçicinin çeviremediği HEIC) cihazın görsel
/// çözücüsüyle en uzun kenarı [maxSide] px PNG'ye çevrilir ([reencode]; testte değiştirilebilir). Kayıpsız PNG büyük
/// fotoğrafta 10 MB'ı aşabilir: o zaman en uzun kenar [fallbackSides] adımlarıyla küçültülerek yeniden denenir.
/// Çözülemezse [PhotoProblem.format], yine de 10 MB'ı aşarsa [PhotoProblem.tooLarge]. EXIF / GPS sunucuda ayrıca
/// temizlenir.
Future<(PreparedPhoto?, PhotoProblem?)> preparePhoto(
  Uint8List raw, {
  Future<Uint8List?> Function(Uint8List raw, int maxSide)? reencode,
  int maxSide = 2048,
  List<int> fallbackSides = const [1600, 1280],
}) async {
  var bytes = raw;
  var mime = LiveDocumentUploader.sniffImageMime(bytes);
  if (mime == null) {
    for (final side in [maxSide, ...fallbackSides.where((s) => s < maxSide)]) {
      final png = await (reencode ?? reencodePng)(raw, side);
      mime = png == null ? null : LiveDocumentUploader.sniffImageMime(png);
      if (png == null || mime == null) return (null, PhotoProblem.format);
      bytes = png;
      if (png.length <= LiveDocumentUploader.maxBytes) break;
    }
  }
  if (bytes.isEmpty || mime == null) return (null, PhotoProblem.format);
  if (bytes.length > LiveDocumentUploader.maxBytes) return (null, PhotoProblem.tooLarge);
  return ((bytes: bytes, mime: mime, name: 'cek.${LiveDocumentUploader.extensionOf(mime)}'), null);
}

/// Cihazın görsel çözücüsüyle (Flutter: iOS ImageIO / Android ImageDecoder, HEIF dahil) çözüp en uzun kenarı
/// [maxSide] px'e indirerek PNG'ye kodlar. Çözülemezse null.
Future<Uint8List?> reencodePng(Uint8List raw, int maxSide) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(raw);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final longest = math.max(descriptor.width, descriptor.height);
    if (longest <= 0) return null;
    final scale = math.min(1.0, maxSide / longest);
    codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (descriptor.width * scale).round()),
      targetHeight: math.max(1, (descriptor.height * scale).round()),
    );
    image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  } on Object {
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}
