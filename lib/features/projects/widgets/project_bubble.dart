import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/api_result.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/projects/project.dart';
import '../../../data/repositories/project_repository.dart';
import '../../../l10n/l10n.dart';
import '../../services/widgets/svc_format.dart';
import 'project_look.dart';

/// [branch] branşında programı olan projeler (Havuzlar'da `yuzme`).
class ProjectHighlightsViewModel extends LoadableViewModel<List<ProjectHighlight>> {
  ProjectHighlightsViewModel(this._repo, this.branch);

  final ProjectRepository _repo;
  final String branch;

  @override
  Object? get memoKey => branch;

  @override
  Future<ApiResult<List<ProjectHighlight>>> fetch() => _repo.highlights(branch: branch);

  @override
  bool isEmpty(List<ProjectHighlight> data) => data.isEmpty;
}

/// Hizmet ekranında alt menünün hemen üstünde yüzen küçük proje balonu (Havuzlar). Projedeki programlar o ekranın
/// listesinde yer almaz (`projeDisi`); balon proje sayfasına götürür, çarpıyla uygulama açık kaldıkça gizlenir.
/// Proje yoksa, yüklenirken, hata olursa ya da proje kaynağı kayıtlı değilse (ekran testleri) hiç çizilmez.
///
/// Ekranın `Scaffold.floatingActionButton`'ına [location] ile konur; alt boşluğu balon kendisi verir. Scaffold bu
/// yuvadan alt dolguyu siler: ekran kendi alt dolgusunu [bottomInset] ile verir (kabuk `extendBody` olduğundan bu,
/// alt menünün yüksekliğidir).
class ProjectBubble extends StatelessWidget {
  const ProjectBubble({super.key, required this.branch, this.bottomInset = 0});

  /// Canlı branş anahtarı (`sporDali`), ör. `yuzme`.
  final String branch;

  /// Ekranın alt dolgusu (`MediaQuery.paddingOf(context).bottom`, yuvanın dışından).
  final double bottomInset;

  /// Alt dolgunun (menünün) üstündeki boşluk.
  static const gap = 36.0;

  /// Sağ alt köşe, kenar boşluksuz.
  static const FloatingActionButtonLocation location = _BottomEnd();

  /// Uygulama açık kaldıkça kapatılan projeler (adres).
  static final _dismissed = <String>{};

  @visibleForTesting
  static void resetDismissed() => _dismissed.clear();

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<ProjectRepository>()) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      create: (_) => ProjectHighlightsViewModel(sl<ProjectRepository>(), branch)..load(),
      child: _Bubble(bottomInset: bottomInset),
    );
  }
}

class _BottomEnd extends FloatingActionButtonLocation {
  const _BottomEnd();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) => Offset(
    g.scaffoldSize.width - g.floatingActionButtonSize.width,
    g.scaffoldSize.height - g.floatingActionButtonSize.height,
  );
}

class _Bubble extends StatefulWidget {
  const _Bubble({required this.bottomInset});

  final double bottomInset;

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  void _dismiss(String slug) => setState(() => ProjectBubble._dismissed.add(slug));

  @override
  Widget build(BuildContext context) {
    final items = switch (context.watch<ProjectHighlightsViewModel>().state) {
      ViewSuccess(:final data) => data,
      ViewLoading(:final previous?) => previous,
      ViewError(:final cached?) => cached,
      _ => const <ProjectHighlight>[],
    };
    final shown = items.where((h) => !ProjectBubble._dismissed.contains(h.project.slug)).firstOrNull;
    // Ortadaki Kartım düğmesi menünün ~27 px üstüne taşar: balon onun da üstünde durur.
    final bottom = widget.bottomInset + ProjectBubble.gap;
    final child = shown == null
        ? const SizedBox.shrink(key: ValueKey('yok'))
        : Padding(
            key: ValueKey(shown.project.slug),
            padding: EdgeInsets.fromLTRB(16, 0, 16, bottom),
            child: ProjectBubbleCard(highlight: shown, onDismiss: () => _dismiss(shown.project.slug)),
          );
    // Gelişte aşağıdan kayarak belirir; "hareketi azalt" açıksa yerinde.
    return AnimatedSwitcher(
      duration: context.reduceMotion ? Duration.zero : AppDurations.sheet,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(0, .4), end: Offset.zero).animate(a), child: child),
      ),
      child: child,
    );
  }
}

/// Balonun kendisi: pembe ikon, "Proje" ve ad; sağda çarpı. Basınca proje sayfası.
class ProjectBubbleCard extends StatelessWidget {
  const ProjectBubbleCard({super.key, required this.highlight, required this.onDismiss});

  final ProjectHighlight highlight;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final project = highlight.project;
    final counts = [
      l.projePoolCounts(highlight.facilityCount, highlight.programCount),
      if (highlight.free) SvcFmt.price(context, 0),
    ].join(' · ');
    const shape = StadiumBorder();
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: p.sf,
        shape: StadiumBorder(side: BorderSide(color: p.pink, width: 1.5)),
        shadows: [BoxShadow(color: p.ink.withValues(alpha: .18), blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Pressable(
              onTap: () => context.push(Routes.project(project.slug)),
              borderRadius: BorderRadius.circular(AppRadii.pill),
              semanticLabel: '${l.projeLabel}, ${project.name}, $counts',
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(5, 5, 4, 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipPath(
                        clipper: const ShapeBorderClipper(shape: shape),
                        child: ProjectIconTile(icon: project.icon, size: easy ? 44 : 38),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l.projeLabel, style: AppTypography.body(easy ? 12 : 11, weight: FontWeight.w900, color: p.pinkT, height: 1.2)),
                            Text(
                              project.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.body(easy ? 16 : 14, weight: FontWeight.w900, color: p.ink, height: 1.25),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Pressable(
            onTap: onDismiss,
            circle: true,
            semanticLabel: l.projeBubbleHide,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(child: AppIcon(AppIcons.close, size: 16, color: p.mut)),
            ),
          ),
          const SizedBox(width: 2),
        ],
      ),
    );
  }
}
