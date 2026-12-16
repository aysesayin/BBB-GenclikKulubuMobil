import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/home/app_link.dart';

/// Panel bağlantısını ([AppLink]) uygulama rotasına çevirir. Bilinmeyen tür → null.
String? routeForLink(AppLink link) {
  final id = link.id;
  final hasId = id != null && id.isNotEmpty;
  return switch (link.type) {
    'opportunity' => hasId ? Routes.opportunity(id) : Routes.opportunities,
    'opportunities' => Routes.opportunities,
    // Yakalanan fırsatın kodu (hikâyede "Kodu göster"); kimliksiz → Fırsatlarım.
    'claim' => hasId ? Routes.opportunityClaimed(id) : Routes.myOpportunities,
    'event' => hasId ? Routes.event(id) : Routes.events,
    'events' => Routes.events,
    'place' => hasId ? Routes.place(id) : Routes.map,
    'map' => Routes.map,
    'youthCenters' => Routes.youthCenters,
    'pools' => Routes.pools,
    'sportsSchools' => Routes.sportsSchools,
    'tennis' => Routes.tennis,
    'games' => Routes.games,
    // Kimlik = bilgi yarışması görev kodu; kodsuz ilk yapılabilir yarışma (mock: tasarımdaki "Cevapla Kazan").
    'quiz' => hasId ? Routes.quizFor(id) : Routes.quiz,
    // Program memnuniyet anketleri (canlı): kimlik varsa form, yoksa liste.
    'survey' => hasId ? Routes.survey(id) : Routes.surveys,
    'surveys' => Routes.surveys,
    'steps' => Routes.steps,
    // Kimlik = görev kodu (birden çok video görevi olabilir); kodsuz ilk yapılabilir video açılır.
    'watchEarn' => hasId ? Routes.watchEarnFor(id) : Routes.watchEarn,
    'dailySpin' => Routes.dailySpin,
    // Genel BU'AN görev detayı (canlı Keşfet "Bugünün Görevleri").
    'task' => hasId ? Routes.task(id) : Routes.buan,
    'invite' => Routes.invite,
    // Kimlik = fotoğraf / fikir görev kodu (o görevin sekmesi); kodsuz ilk sekme.
    'photoReport' => hasId ? Routes.photoReportFor(id) : Routes.photoReport,
    'reward' => hasId ? Routes.reward(id) : Routes.market,
    'market' => Routes.market,
    'buan' => Routes.buan,
    'league' => Routes.league,
    'badges' => Routes.badges,
    'history' => Routes.history,
    'story' => hasId ? Routes.story(id) : null,
    'card' => Routes.card,
    'applications' => Routes.applications,
    'profile' => Routes.profile,
    // Slayttaki üyelik butonu ("Hemen Üye Ol"; yalnız misafirde gelir): misafir profilindeki gibi ilgi alanlarıyla başlar.
    'register' => Routes.interests,
    'login' => Routes.login,
    'notifications' => Routes.notifications,
    'support' => Routes.support,
    'search' => Routes.search,
    'coupons' => Routes.coupons,
    'discounts' => Routes.discounts,
    'myGifts' => Routes.myGifts,
    'points' => Routes.points,
    // CMS içeriği (haber, duyuru, sayfa) ve SSS uygulama içinde; yüzme programı seans ekranında.
    'content' => hasId ? Routes.content(id) : Routes.news,
    'news' => Routes.news,
    'announcements' => Routes.announcements,
    'faq' => hasId ? Routes.faqQuestion(id) : Routes.faq,
    'sessions' => hasId ? Routes.sessions(id) : Routes.pools,
    _ => null,
  };
}

const _tabRoots = {Routes.home, Routes.opportunities, Routes.card, Routes.buan, Routes.profile};

/// Alt navigasyon sekmesi kökü mü (go ile açılır)?
bool isTabRoot(String route) => _tabRoots.contains(route);

/// Sekme köklerine `go` (sekme değişir), diğer her yere `push` (geri dönülebilir).
void openRoute(BuildContext context, String route) {
  if (isTabRoot(route)) {
    context.go(route);
  } else {
    context.push(route);
  }
}

/// Canlıda karşılığı olmayan ekrana giden kısayol / kart hiç çizilmez ("Yakında" yok).
bool isHiddenRoute(String? route) => route != null && ApiConfig.isLive && Routes.isLiveUnavailable(route);

/// [AppLink]'i açar: `web` (yalnız https) tarayıcıda; eşlenemeyen bağlantı sessizce yok sayılır.
void openLink(BuildContext context, AppLink? link) {
  if (link == null) return;
  if (link.type == 'web') {
    final uri = Uri.tryParse(link.id ?? '');
    if (uri == null || uri.scheme != 'https') return;
    // Bursa Hesabı'na yalnız giriş/üyelik için gidilir: oraya giden içerik bağlantısı Hesap Ayarları'nı açar.
    if (ApiConfig.isBursaHesap(uri)) {
      openRoute(context, Routes.settings);
    } else {
      unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
    }
    return;
  }
  final route = routeForLink(link);
  if (route != null) openRoute(context, route);
}

/// API'deki 1–6 karo tonunu palete çevirir.
Color toneColor(AppPalette p, int tone) => p.tiles[(tone - 1).clamp(0, 5)];
