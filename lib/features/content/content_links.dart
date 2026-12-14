import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/live/mappers/place_mappers.dart';
import '../home/home_links.dart';

/// İçerikteki bağlantı (`/…` site yolu, `https://`, `mailto:`, `tel:`): site yolu uygulama ekranına, karşılığı
/// olmayan ve dış adres tarayıcıya; e-posta ve telefon sistem uygulamasına.
void openSiteHref(BuildContext context, String href) {
  final lower = href.toLowerCase();
  if (lower.startsWith('mailto:') || lower.startsWith('tel:')) {
    final uri = Uri.tryParse(href);
    if (uri != null) unawaited(launchUrl(uri));
    return;
  }
  openLink(context, HomeContentMappers.linkFor(href));
}
