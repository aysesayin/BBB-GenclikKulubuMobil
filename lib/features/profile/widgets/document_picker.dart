import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../view_model/picked_document.dart';

/// Belge yüklemede seçilebilen dosya türleri: sunucu `DosyaDogrulayici` ve site `BELGE_KURALI` ile aynı.
const documentExtensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp'];

/// Nitelik belgesi (site `NITELIK_BELGE_KURALI`): WebP yok.
const qualificationExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

enum _Source { camera, gallery, files }

/// Kamera, galeri ya da dosyalardan (PDF) seçim sunar ve seçileni [PickedDocument] olarak döndürür.
/// [files] dosyalardan seçilebilecek uzantılardır; boşsa yalnız görsel seçilir (profil fotoğrafı).
/// [PickedDocument.maxBytes]'ı aşan dosya kopyalanmaz; çağıran [PickedDocument.tooLarge] ile engeller.
/// [maxDimension] verilirse kamera/galeri görseli iki kenarda da bu boya küçültülür (profil fotoğrafı: 1600).
Future<PickedDocument?> pickDocument(BuildContext context, {List<String> files = documentExtensions, double? maxDimension}) async {
  final l = context.l10n;
  final source = await AppSheet.show<_Source>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SourceRow(icon: AppIcons.camera, label: l.profileDiscountPickCamera, onTap: () => Navigator.of(ctx).pop(_Source.camera)),
        const SizedBox(height: 8),
        _SourceRow(icon: AppIcons.grid, label: l.profileDiscountPickGallery, onTap: () => Navigator.of(ctx).pop(_Source.gallery)),
        if (files.isNotEmpty) ...[
          const SizedBox(height: 8),
          _SourceRow(icon: AppIcons.book, label: l.docPickFiles, onTap: () => Navigator.of(ctx).pop(_Source.files)),
        ],
      ],
    ),
  );
  switch (source) {
    case null:
      return null;
    case _Source.files:
      return _pickFile(files);
    case _Source.camera || _Source.gallery:
      final file = await ImagePicker().pickImage(
        source: source == _Source.camera ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 85,
        maxWidth: maxDimension ?? 2400,
        maxHeight: maxDimension,
      );
      if (file == null) return null;
      return PickedDocument(path: file.path, name: file.name, sizeBytes: await file.length());
  }
}

/// Telefonun dosya seçicisi. Android `content://` adresi verirse (yerel yol yok) dosya geçici klasöre kopyalanır.
Future<PickedDocument?> _pickFile(List<String> extensions) async {
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: extensions);
  if (file == null) return null;
  final size = file.lengthSync() ?? await file.length() ?? 0;
  final picked = PickedDocument(path: file.path ?? '', name: file.name, sizeBytes: size);
  if (picked.path.isNotEmpty || picked.tooLarge) return picked;
  final dir = await Directory.systemTemp.createTemp('belge');
  final copy = File('${dir.path}${Platform.pathSeparator}${file.name}');
  await copy.writeAsBytes(await file.readAsBytes(), flush: true);
  return PickedDocument(path: copy.path, name: file.name, sizeBytes: await copy.length());
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.icon, required this.label, required this.onTap});

  final String icon, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      onTap: onTap,
      color: p.bg,
      radius: AppRadii.md,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          AppIcon(icon, size: 22, color: p.teal),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}
