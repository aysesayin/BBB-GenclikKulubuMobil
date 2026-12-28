import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/projects/project.dart';
import '../../../l10n/l10n.dart';
import '../../projects/widgets/project_look.dart';

/// "Projeler" (kısayolların altında): tek proje tam genişlik kart, birden çoğu yana kayar. Karta basınca proje
/// sayfası açılır. Proje yoksa blok hiç çizilmez ([HomeViewModel.blocksOf]).
class HomeProjects extends StatelessWidget {
  const HomeProjects({super.key, required this.projects});

  final List<ProjectSummary> projects;

  @override
  Widget build(BuildContext context) {
    final single = projects.length == 1;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: context.l10n.projeTitle),
          if (single)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
              child: HomeProjectCard(project: projects.first),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < projects.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      SizedBox(width: 300, child: HomeProjectCard(project: projects[i])),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Proje kartı, yukarıdan görülen havuz gibi: üstte proje (ikon, ad, "4 tesis · 16 program"), altta her tesis bir
/// kulvar (kulvar numarası, tesis adı, program sayısı); kulvarları şamandıralı ip ayırır. Üst kısma basınca proje
/// sayfası açılır, kulvara basınca o tesis seçili. Tesisler okunamadıysa yalnız üst kısım.
class HomeProjectCard extends StatelessWidget {
  const HomeProjectCard({super.key, required this.project});

  final ProjectSummary project;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final counts = l.projeCounts(project.facilityCount, project.programCount);
    final lanes = project.facilities;
    final br = BorderRadius.circular(AppRadii.lg);
    return DecoratedBox(
      // Havuzun kenarı: beyaz karo bandı.
      decoration: BoxDecoration(color: p.sf, borderRadius: br, boxShadow: p.cardShadow),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.lg - 5),
          child: ColoredBox(
            color: p.mapWater,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Pressable(
                  onTap: () => context.push(Routes.project(project.slug)),
                  semanticLabel: [
                    l.projeLabel,
                    project.name,
                    counts,
                    if (project.summary.isNotEmpty) project.summary,
                  ].join(', '),
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 12, 14),
                      child: Row(
                        children: [
                          ProjectIconTile(icon: project.icon, size: easy ? 56 : 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  project.name,
                                  style: AppTypography.display(easy ? 21 : 19, color: p.ink, height: 1.15),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  counts,
                                  style: AppTypography.body(easy ? 15 : 13, weight: FontWeight.w800, color: p.ink),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _Round(child: AppIcon(AppIcons.chevronRight, size: 18, color: p.ink)),
                        ],
                      ),
                    ),
                  ),
                ),
                for (var i = 0; i < lanes.length; i++) ...[
                  const _LaneRope(),
                  _Lane(project: project, facility: lanes[i], number: i + 1, light: i.isEven),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bir kulvar: numara (başlangıç bloğu), tesis adı, program sayısı.
class _Lane extends StatelessWidget {
  const _Lane({required this.project, required this.facility, required this.number, required this.light});

  final ProjectSummary project;
  final ProjectFacility facility;
  final int number;

  /// Kulvarlar sırayla bir açık bir koyu.
  final bool light;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final count = facility.programCount > 0 ? l.projeProgramCount(facility.programCount) : null;
    return Pressable(
      onTap: () => context.push(Routes.project(project.slug, facility: facility.id)),
      semanticLabel: [facility.name, ?count].join(', '),
      child: ExcludeSemantics(
        child: ColoredBox(
          color: light ? Color.alphaBlend(p.sf.withValues(alpha: .22), p.mapWater) : Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: easy ? 56 : 48),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 12, 6),
              child: Row(
                children: [
                  Container(
                    width: easy ? 32 : 28,
                    height: easy ? 32 : 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(8)),
                    child: Text('$number', style: AppTypography.display(easy ? 18 : 16, color: p.ink, height: 1)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      facility.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(easy ? 16 : 14, weight: FontWeight.w800, color: p.ink),
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      count,
                      style: AppTypography.body(easy ? 14 : 12, weight: FontWeight.w800, color: p.ink),
                    ),
                  ],
                  const SizedBox(width: 4),
                  AppIcon(AppIcons.chevronRight, size: 16, color: p.ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kulvar ipi: sırayla pembe ve beyaz şamandıralar.
class _LaneRope extends StatelessWidget {
  const _LaneRope();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: SizedBox(
        height: 8,
        width: double.infinity,
        child: CustomPaint(
          painter: _RopePainter(a: p.pink, b: p.sf),
        ),
      ),
    );
  }
}

class _RopePainter extends CustomPainter {
  const _RopePainter({required this.a, required this.b});

  final Color a, b;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 11.0, w = 8.0;
    final y = size.height / 2;
    final count = (size.width / step).ceil();
    final pa = Paint()..color = a;
    final pb = Paint()..color = b;
    for (var i = 0; i < count; i++) {
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(i * step + step / 2, y), width: w, height: 6),
        const Radius.circular(3),
      );
      canvas.drawRRect(r, i.isEven ? pa : pb);
    }
  }

  @override
  bool shouldRepaint(_RopePainter old) => old.a != a || old.b != b;
}

/// Beyaz yuvarlak içinde ok.
class _Round extends StatelessWidget {
  const _Round({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: context.palette.sf, shape: BoxShape.circle),
    child: child,
  );
}
