import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Faturayı telefonun paylaş / aç penceresine verir; dosya geçici klasördedir ve pencere kapanınca silinir. Klasör adı
/// `belge*`: silinemezse açılıştaki ve çıkıştaki temizlik ([PickedFiles]) alır.
Future<void> shareInvoicePdf(Uint8List bytes, {required String name, Rect? origin}) async {
  final dir = await (await getTemporaryDirectory()).createTemp('belgefatura');
  try {
    final file = File('${dir.path}${Platform.pathSeparator}${invoiceFileName(name)}');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/pdf')], sharePositionOrigin: origin));
  } finally {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // sonraki temizlikte silinir
    }
  }
}

/// Belge numarası dosya adı olur; harf, rakam, `-` ve `_` dışındakiler atılır.
@visibleForTesting
String invoiceFileName(String name) {
  final clean = name.replaceAll(RegExp('[^A-Za-z0-9_-]'), '');
  return '${clean.isEmpty ? 'fatura' : clean}.pdf';
}
