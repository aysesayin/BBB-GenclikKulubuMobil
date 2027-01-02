import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Kamera, galeri ve dosya seçiminin telefonda bıraktığı kopyalar (kimlik, sağlık raporu, veli izni fotoğrafı olabilir).
/// Eklentiler seçileni uygulamanın geçici klasörüne kopyalar ve silmez; yükleme bitince kopyaya gerek kalmaz.
abstract final class PickedFiles {
  /// Android image_picker `<uuid>/<ad>`, `<uuid><sayı>.jpg` ve küçültülmüş `scaled_*`; iOS `image_picker_*`; file_picker
  /// `file_picker/` (iOS'ta `<uuid>/<ad>`); uygulamanın kendi kopyası `belge*/` (document_picker, fatura PDF'i); paylaşılan
  /// dosyanın kopyası `share_plus/` (Android).
  static final _pattern = RegExp(
    r'^(scaled_.*|image_picker_.*|file_picker|share_plus|belge\w*|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}.*)$',
    caseSensitive: false,
  );

  static bool isPicked(String name) => _pattern.hasMatch(name);

  /// Kopyaları siler: çıkışta (kişi değişebilir) ve açılışta. [before] verilirse yalnız ondan önce yazılanlar silinir;
  /// açılıştan hemen sonra seçilen belgeye dokunulmaz. Hata fırlatmaz.
  static Future<void> purge({DateTime? before}) async {
    if (kIsWeb) return;
    try {
      final dirs = {(await getTemporaryDirectory()).path, Directory.systemTemp.path};
      for (final path in dirs) {
        await purgeIn(Directory(path), before: before);
      }
    } on Object catch (e) {
      debugPrint('[picked] $e');
    }
  }

  @visibleForTesting
  static Future<void> purgeIn(Directory dir, {DateTime? before}) async {
    await for (final e in dir.list(followLinks: false)) {
      if (!isPicked(e.path.split(Platform.pathSeparator).last)) continue;
      try {
        if (before != null && !(await e.stat()).modified.isBefore(before)) continue;
        await e.delete(recursive: true);
      } on FileSystemException {
        // silinemeyen kopya sonraki açılışta yeniden denenir
      }
    }
  }
}
