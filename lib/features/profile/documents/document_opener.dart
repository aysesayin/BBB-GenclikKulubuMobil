import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/api_result.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/consent_repository.dart';
import '../../../l10n/l10n.dart';
import '../widgets/profile_ui.dart';

/// Belgelerim satırı: `dosya/{id}?goruntule=true` süreli adresini telefonun görüntüleyicisinde açar (adres kısa
/// ömürlü olduğundan saklanmaz). Uç yoksa (mock) ya da belge erişilemezse kısa uyarı çıkar.
Future<void> openUserDocument(BuildContext context, String documentId) async {
  final l = context.l10n;
  final repo = sl.isRegistered<ConsentRepository>() ? sl<ConsentRepository>() : null;
  if (repo == null) return;
  final r = await repo.documentUrl(documentId);
  if (!context.mounted) return;
  switch (r) {
    case Failure(:final error):
      showProfileSnack(context, errorMessageOf(context, error));
    case Success(:final data):
      var ok = false;
      try {
        ok = await launchUrl(data, mode: LaunchMode.externalApplication);
      } on Object {
        ok = false; // görüntüleyici yok
      }
      if (!ok && context.mounted) showProfileSnack(context, l.hspDocumentOpenFailed);
  }
}
