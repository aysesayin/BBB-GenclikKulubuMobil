import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../l10n/l10n.dart';
import 'profile_ui.dart';

/// Canlı mod: kimlik / iletişim / parola / çocuk / hesap silme merkezi hesapta (hesap.bursa.bel.tr) yönetilir.
/// Sayfayı dış tarayıcıda açar; açılamazsa kısa uyarı gösterir.
Future<void> openBursaHesap(BuildContext context) async {
  final l = context.l10n;
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(ApiConfig.bursaHesapUrl), mode: LaunchMode.externalApplication);
  } on Object {
    ok = false;
  }
  if (!ok && context.mounted) showProfileSnack(context, l.profileChildrenCentralOpenFailed);
}
