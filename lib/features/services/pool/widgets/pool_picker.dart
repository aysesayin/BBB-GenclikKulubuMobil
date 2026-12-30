import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/facility.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/svc_format.dart';

/// Yatay havuz kartları (radyo grubu): tesis fotoğrafı, ad, ilçe ve kaç hizmette kayıt açık olduğu.
/// Seçili kart 3 px ink çerçeve + sert gölge + fotoğrafın köşesinde onay rozeti (koyu temada da ≥ 3:1, WCAG 1.4.11).
class PoolPicker extends StatelessWidget {
  const PoolPicker({super.key, required this.pools, required this.selectedId, required this.onSelect});

  final List<Pool> pools;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => Semantics(
        label: context.l10n.svcPoolPickerLabel,
        container: true,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < pools.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                _PoolCard(pool: pools[i], selected: pools[i].id == selectedId, onTap: () => onSelect(pools[i].id)),
              ],
            ],
          ),
        ),
      );
}

class _PoolCard extends StatelessWidget {
  const _PoolCard({required this.pool, required this.selected, required this.onTap});

  final Pool pool;
  final bool selected;
  final VoidCallback onTap;

  static const _photoHeight = 100.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final width = context.easyMode ? 184.0 : 160.0;
    final open = pool.openCount;
    final name = pool.id == offSitePoolId ? l.svcOffSiteTitle : pool.name;
    final status = open == null ? null : (open > 0 ? l.havuzOpenCount('$open') : l.havuzNoneOpen);
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      selected: selected,
      // Tek seçimli grup: ekran okuyucu "seçili / seçili değil" ile radyo olarak okur (WCAG 4.1.2).
      checked: selected,
      inMutuallyExclusiveGroup: true,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      semanticLabel: [name, pool.district, ?status].where((s) => s.isNotEmpty).join(', '),
      child: ExcludeSemantics(
          child: AnimatedContainer(
            duration: AppDurations.chip,
            width: width,
            decoration: BoxDecoration(
              color: p.sf,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              // `ink` iki temada da zeminden ≥ 3:1 ayrışır (`onTile` koyu temada zeminle aynıydı).
              border: Border.all(color: selected ? p.ink : Colors.transparent, width: 3),
              boxShadow: selected ? [BoxShadow(color: p.onTile, offset: const Offset(4, 4))] : p.cardShadow,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.lg - 3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: _photoHeight,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Photo(pool: pool, width: width),
                        if (selected)
                          PositionedDirectional(
                            top: 8,
                            end: 8,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle, border: Border.all(color: p.sf, width: 2)),
                              alignment: Alignment.center,
                              child: AppIcon(AppIcons.check, size: 14, color: p.isDark ? p.onTile : p.paper, strokeWidth: 3),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.3),
                        ),
                        if (pool.district.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            pool.district,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut),
                          ),
                        ],
                        if (status != null)
                          Text(
                            status,
                            maxLines: 2,
                            style: AppTypography.body(12, weight: FontWeight.w800, color: open! > 0 ? p.successText : p.mut),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ),
    );
  }
}

/// Tesis fotoğrafı; yoksa ya da yüklenemezse karo renginde dalga çizimi.
class _Photo extends StatelessWidget {
  const _Photo({required this.pool, required this.width});

  final Pool pool;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tint = SvcFmt.tile(p, pool.tile);
    final waves = ColoredBox(
      color: tint,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: SvgArt(
          '<svg viewBox="0 0 150 78" preserveAspectRatio="none">'
          '<path d="M0 50c15 0 15-8 30-8s15 8 30 8 15-8 30-8 15 8 30 8 15-8 30-8v36H0z" fill="${p.primary.hex}" fill-opacity=".55"/>'
          '<path d="M0 60c15 0 15-6 30-6s15 6 30 6 15-6 30-6 15 6 30 6 15-6 30-6v24H0z" fill="${p.teal.hex}" fill-opacity=".45"/></svg>',
          width: width,
          height: 78,
          fit: BoxFit.fill,
        ),
      ),
    );
    final url = pool.imageUrl;
    if (url == null) return waves;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      memCacheWidth: imageCacheWidth(context, width: width, height: _PoolCard._photoHeight),
      placeholder: (_, _) => ColoredBox(color: tint),
      errorWidget: (_, _, _) => waves,
    );
  }
}
