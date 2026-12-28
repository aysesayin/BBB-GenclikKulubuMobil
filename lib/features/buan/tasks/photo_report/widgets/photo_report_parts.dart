import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/utils/image_sizing.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan_tasks/photo_report.dart';
import '../../../../../l10n/l10n.dart';
import '../../widgets/task_icons.dart';
import '../view_model/photo_report_view_model.dart';
import 'photo_report_texts.dart';

/// 220 px fotoğraf alanı: seçilmediyse illüstrasyon + yönerge, seçildiyse önizleme. Sağ altta kamera / galeri
/// düğmeleri ([onCamera] / [onGallery] null → pasif: sekme gönderime kapalı). [issue]: sorun teması renkleri.
class PhotoStage extends StatelessWidget {
  const PhotoStage({super.key, required this.photo, required this.issue, required this.onCamera, required this.onGallery});

  final Uint8List? photo;
  final bool issue;
  final VoidCallback? onCamera, onGallery;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final glass = p.paper.withValues(alpha: .92);
    Widget round(String icon, String label, VoidCallback? onTap) =>
        AppIconButton(icon: icon, semanticLabel: label, onPressed: onTap, background: glass, color: p.onTile, iconSize: 20);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 220,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photo != null)
              Semantics(
                image: true,
                label: l.taskReportPhotoPreview,
                // Çekilen fotoğraf (2048 px'e kadar) 220 px'lik kutu boyunda çözülür: bellekte ~12 MB yerine kutu kadar.
                child: Image.memory(photo!, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: imageCacheWidth(context, height: 220)),
              )
            else ...[
              ColoredBox(color: issue ? p.tile3 : p.tile2),
              SvgArt(
                '<svg viewBox="0 0 353 220"><rect x="0" y="150" width="353" height="70" fill="${p.secondary.hex}" opacity=".7"/>'
                '<rect x="150" y="40" width="44" height="130" rx="4" fill="${p.buanFill.hex}" opacity=".8"/>'
                '<path d="M146 44 L172 14 L198 44 Z" fill="${p.buanFill.hex}"/><circle cx="172" cy="70" r="12" fill="${p.paper.hex}"/>'
                '<path d="M172 62v8l5 3" stroke="${p.onTile.hex}" stroke-width="2" fill="none"/><circle cx="290" cy="50" r="22" fill="${p.cta.hex}"/>'
                '<path d="M30 150 q20-40 40 0M60 150 q20-50 40 0" fill="${p.grnT.hex}" opacity=".6"/></svg>',
                fit: BoxFit.cover,
              ),
              Positioned(
                top: 14,
                left: 14,
                right: 14,
                child: Center(
                  // Dar ekranda / büyük yazıda yönlendirme iki satıra iner, kesilmez.
                  child: TagBadge(label: l.taskPhotoEmptyPrompt, background: glass, foreground: p.onTile, maxLines: 2),
                ),
              ),
            ],
            PositionedDirectional(
              end: 12,
              bottom: 12,
              child: Row(
                children: [
                  round(TaskIcons.cameraAlt, photo == null ? l.taskPhotoCamera : l.taskPhotoRetakeCamera, onCamera),
                  const SizedBox(width: 8),
                  round(TaskIcons.gallery, l.taskPhotoGallery, onGallery),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Konum rızası: başlık + durum satırı + anahtar (varsayılan kapalı); satırın tamamı dokunulabilir. Açılınca izin
/// istenir; izin yoksa anahtar kapanır ve "konumsuz gönderilir" yazar.
class LocationConsentRow extends StatelessWidget {
  const LocationConsentRow({super.key, required this.value, required this.status, required this.onChanged});

  final bool value;
  final LocationStatus status;

  /// null → pasif (gönderiliyor ya da sekme kapalı).
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final change = onChanged;
    final busy = status == LocationStatus.loading;
    final subtitle = switch (status) {
      LocationStatus.loading => l.taskPhotoLocationLoading,
      LocationStatus.added => l.taskPhotoLocationAdded,
      LocationStatus.denied => l.taskPhotoLocationDeniedNote,
      LocationStatus.none => l.taskPhotoLocationSwitchHint,
    };
    return MergeSemantics(
      child: Pressable(
        onTap: change == null || busy ? null : () => change(!value),
        borderRadius: BorderRadius.circular(18),
        child: DecoratedBox(
          decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 8, 10),
            child: Row(
              children: [
                AppIcon(AppIcons.pinSimple, size: 18, color: p.ink, strokeWidth: 2.4),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.taskPhotoLocationSwitch, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink)),
                      const SizedBox(height: 2),
                      Semantics(
                        liveRegion: status != LocationStatus.none,
                        child: Text(
                          subtitle,
                          style: AppTypography.body(12, height: 1.35, color: status == LocationStatus.denied ? p.warningText : p.mut),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch(value: value, onChanged: change == null || busy ? null : change),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Gönderilerim" satırı: küçük görsel (yalnız sahibine kısa ömürlü adresle; hazır değilse yer tutucu), başlık,
/// tarih · tür / konu · ret gerekçesi, moderasyon durumu.
class PhotoReportRow extends StatelessWidget {
  const PhotoReportRow({super.key, required this.report, required this.tile, this.imageUrl});

  final PhotoReport report;
  final Color tile;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final (String label, Color bg, Color fg, String icon) = switch (report.status) {
      ReportStatus.approved => (l.taskPhotoStatusApproved(Fmt.signed(report.reward)), p.grnS, p.grnT, AppIcons.check),
      ReportStatus.pending => (l.taskPhotoStatusPending, p.yelS, p.warningText, AppIcons.clock),
      ReportStatus.rejected => (l.taskPhotoStatusRejected, p.pinkS, p.pinkT, AppIcons.close),
    };
    final note = report.statusNote ?? '';
    final topic = report.topic;
    final kind = report.typeLabel.isNotEmpty
        ? report.typeLabel
        : topic != null
        ? reportTopicLabel(l, topic)
        : (report.photo ? l.taskReportKindPhoto : l.taskReportKindIdea);
    final sub = [
      Fmt.pattern('d MMM', locale).format(report.createdAt.toLocal()),
      if (kind.isNotEmpty) kind,
      if (note.isNotEmpty) report.status == ReportStatus.rejected ? l.taskReportRejectReason(note) : note,
    ].join(' · ');
    final placeholder = ColoredBox(
      color: tile,
      child: Center(
        child: AppIcon(report.photo ? TaskIcons.cameraAlt : AppIcons.sparkle, size: 18, color: p.onTile, strokeWidth: 2.2),
      ),
    );
    final url = imageUrl;
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox.square(
              dimension: 44,
              // Kişinin kendi fotoğrafı: imzalı adres saklanmaz, görsel diske önbelleğe alınmaz (yalnız bellekte).
              child: url == null
                  ? ExcludeSemantics(child: placeholder)
                  : Image.network(
                      url,
                      fit: BoxFit.cover,
                      cacheWidth: 132,
                      semanticLabel: l.taskReportPhotoPreview,
                      errorBuilder: (_, _, _) => Semantics(label: l.taskReportPhotoUnavailable, child: placeholder),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink),
                ),
                const SizedBox(height: 2),
                // Tarih / sayı harf ortasından bölünmesin ("1|2").
                UnbrokenText(
                  sub,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(12, color: p.mut),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            // Büyük yazıda içeriğe göre uzar (WCAG 1.4.4).
            constraints: const BoxConstraints(minHeight: 26),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(icon, size: 12, color: fg, strokeWidth: 3),
                const SizedBox(width: 4),
                Text(
                  label,
                  maxLines: 1,
                  style: AppTypography.body(12, weight: FontWeight.w900, color: fg),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
