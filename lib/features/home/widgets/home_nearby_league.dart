import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_feed.dart';
import '../../../l10n/l10n.dart';
import '../../map/location/location_provider.dart';
import '../../places/utils/directions.dart';
import '../view_model/home_view_model.dart';
import 'home_nearby_map.dart';

/// "Yakınındaki Yerler" (tasarım A1d): mini harita ([HomeNearbyMap]) ve altında şerit. Konum biliniyorsa şeritte en
/// yakın yer, mesafesi ve yol tarifi düğmesi; bilinmiyorsa "Konumu aç" (izin ister, verilirse [onLocated] akışı
/// yeniler). Haritaya dokununca canlıda en yakın tesis, konum yokken ya da mock'ta harita açılır.
class HomeNearbyCard extends StatelessWidget {
  const HomeNearbyCard({super.key, required this.nearby, this.onLocated, this.location = const GeolocatorLocationProvider()});

  final HomeNearby nearby;

  /// Konum izni yeni verildi: akışı yeniden yükler.
  final Future<void> Function()? onLocated;

  final LocationProvider location;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final nearest = nearby.located ? nearby.places.first : null;
    void open() => context.push(ApiConfig.isLive && nearest != null ? Routes.place(nearest.id) : Routes.map);
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: l.homeNearbyTitle, actionLabel: l.homeNearbyOpenMap, onAction: () => context.push(Routes.map)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: AppCard(
              padding: EdgeInsets.zero,
              clip: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Harita önizlemesi yalnız çizim (kaydırılmaz): kartın üst parçası gibi basılır.
                  Pressable(
                    onTap: open,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
                    semanticLabel: l.homeNearbySemantics,
                    child: HomeNearbyMap(nearby: nearby),
                  ),
                  if (nearest != null) _NearestStrip(place: nearest, onOpen: open) else _LocationOffStrip(onLocate: () => _locate(context)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// İzni ister; verilirse akışı yeniler. Kalıcı retten sonra uygulama ayarları açılır, diğer hatada bilgi verilir.
  Future<void> _locate(BuildContext context) async {
    final r = await location.current();
    if (!context.mounted) return;
    if (r.isOk) {
      await onLocated?.call();
    } else if (r.status == LocationStatus.deniedForever) {
      await location.openSettings();
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.homeNearbyLocationFailed)));
    }
  }
}

/// En yakın yerin adı, mesafesi ve yol tarifi düğmesi (koordinatı yoksa düğme çizilmez).
class _NearestStrip extends StatelessWidget {
  const _NearestStrip({required this.place, required this.onOpen});

  final HomeNearbyPlace place;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final m = place.distanceMeters;
    final directions = directionsUri(place.lat, place.lng);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Pressable(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                    ),
                    Text(
                      m == null ? nearbyKindLabel(l, place.kind) : l.homeNearbyAway(formatDistance(context, m)),
                      style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (directions != null) ...[
            const SizedBox(width: 12),
            Pressable(
              onTap: () => openDirections(context, directions, failureMessage: l.homeNearbyDirectionsFailed),
              scale: PressScale.small,
              circle: true,
              semanticLabel: l.homeNearbyDirections,
              child: Container(
                width: AppSpacing.minTouch,
                height: AppSpacing.minTouch,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.cta, shape: BoxShape.circle),
                child: AppIcon(_directions, size: 24, color: p.onCta, strokeWidth: 2),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Yol tarifi: baklava levhada sağa dönüş oku (harita uygulamalarındaki gibi).
  static const _directions = 'M12 2.8 21.2 12 12 21.2 2.8 12zM9.5 15v-2.5a1.5 1.5 0 0 1 1.5-1.5h4.5M13.5 8.5 16 11l-2.5 2.5';
}

/// Konum bilinmiyor: "Konumun kapalı" ve "Konumu aç" düğmesi.
class _LocationOffStrip extends StatelessWidget {
  const _LocationOffStrip({required this.onLocate});

  final VoidCallback onLocate;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.homeNearbyLocationOff, style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink)),
                Text(l.homeNearbyLocationHint, style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Pressable(
            onTap: onLocate,
            borderRadius: BorderRadius.circular(22),
            child: Container(
              height: AppSpacing.minTouch,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: p.cta, borderRadius: BorderRadius.circular(22)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(AppIcons.pin, size: 16, color: p.onCta, strokeWidth: 2.4),
                  const SizedBox(width: 6),
                  Text(l.homeNearbyLocationCta, style: AppTypography.body(13, weight: FontWeight.w900, color: p.onCta)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Haftalık lig kartı → Lig.
class HomeLeagueCard extends StatelessWidget {
  const HomeLeagueCard({super.key, required this.league});

  final HomeLeague league;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (days, hours) = HomeViewModel.remaining(league.secondsLeft);
    final title = l.homeLeagueTitle(league.tier);
    final subtitle = l.homeLeagueSubtitle(league.rank, days, hours);
    final status = league.topTier
        ? l.buanLeagueTierOnly(league.tier)
        : league.pointsToPromotion <= 0
        ? l.buanLeagueInPromotion
        : l.homeLeaguePromotion(Fmt.number(league.pointsToPromotion));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
      child: AppCard(
        radius: AppRadii.card,
        onTap: () => context.push(Routes.league),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(16)),
                  child: AppIcon(AppIcons.trophy, size: 26, color: p.ctaShadow, strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(title, style: AppTypography.display(19, color: p.ink)),
                      ),
                      Text(subtitle, style: AppTypography.body(13, color: p.mut)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Dolgu izde ≥ 3:1 (WCAG 1.4.11).
            AppProgressBar(value: league.progress, height: 10, color: p.grnT),
            const SizedBox(height: 12),
            Text(
              status,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.grnT),
            ),
          ],
        ),
      ),
    );
  }
}
