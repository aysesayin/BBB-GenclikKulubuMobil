import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_items.dart';
import '../../../l10n/l10n.dart';
import '../home_links.dart';
import 'home_icons.dart';
import 'home_soon.dart';

/// Hikâye halkaları: izlenmemiş → yeşil-turkuaz-mor gradyan, izlenmiş → çizgi rengi.
///
/// [HomeStories.comingSoon]: hikâye backend'i gelene dek (canlı) ilk tasarımdaki aynı halka şeridi — aynı ölçü,
/// ikon ve tonlar; halkalar izlenmiş renginde, alt kenarlarında "Yakında" etiketi, adlar hikâye türü (sahte içerik
/// yok). Dokununca "Çok yakında" sayfası açılır.
class HomeStories extends StatelessWidget {
  const HomeStories({super.key, required List<HomeStory> this.stories});

  const HomeStories.comingSoon({super.key}) : stories = null;

  /// null → "Yakında" halkaları ([soonSlots]).
  final List<HomeStory>? stories;

  /// Tasarımdaki beş halkanın türü, ikonu ve tonu (Yeni Fırsat · Gençlik Kampı · Konser · Duyuru · Uludağ).
  static const soonSlots = <(String, String, int)>[
    ('deals', 'tag', 1),
    ('camps', 'tent', 2),
    ('concerts', 'music', 6),
    ('news', 'megaphone', 3),
    ('trips', 'mountain', 4),
  ];

  static String _soonLabel(AppLocalizations l, String kind) => switch (kind) {
    'deals' => l.homeSoonStoryDeals,
    'camps' => l.homeSoonStoryCamps,
    'concerts' => l.homeSoonStoryConcerts,
    'news' => l.homeSoonStoryNews,
    _ => l.homeSoonStoryTrips,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final soon = stories == null;
    final items =
        stories ??
        [
          for (final (kind, icon, tone) in soonSlots)
            HomeStory(id: 'soon.$kind', label: _soonLabel(l, kind), icon: icon, tone: tone, seen: true),
        ];
    return Semantics(
      container: true,
      label: soon ? l.homeSoonItemSemantics(l.homeStoriesSemantics) : l.homeStoriesSemantics,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        // Halkalar tasarımdaki yerinde (ilki 20 px'te, aralık 14): her halka kendi sütununun ortasında.
        padding: const EdgeInsets.fromLTRB(20 - _StoryRing.gap / 2, 18, 20 - _StoryRing.gap / 2, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final s in items) _StoryRing(story: s, soon: soon)],
        ),
      ),
    );
  }
}

class _StoryRing extends StatelessWidget {
  const _StoryRing({required this.story, this.soon = false});

  final HomeStory story;

  /// "Yakında" halkası: etiketli, dokununca "Çok yakında" sayfası.
  final bool soon;

  /// Tasarım: 68 px halka, halkalar arası 14 px. Her halka [pitch] genişliğinde bir sütunun ortasında durur; ad bu
  /// sütundan taşmaz, böylece büyük yazıda ya da uzun adda komşu adın üstüne binmez.
  static const ringSize = 68.0, gap = 14.0, pitch = ringSize + gap;

  /// Adın tek satırda kalabileceği en geniş ölçü. Biraz uzun ad ("Gençlik Kampı" 83 px) satır atlamaz, sütuna
  /// sığacak kadar (en çok ~%5) küçülür; daha uzunu iki satıra iner.
  static const _labelMaxWidth = pitch * 1.05;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final ring = Container(
      width: ringSize,
      height: ringSize,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: story.seen ? null : p.storyRing,
        color: story.seen ? p.line : null,
      ),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: toneColor(p, story.tone),
          border: Border.all(color: p.bg, width: 3),
        ),
        child: AppIcon(HomeIcons.of(story.icon), size: 26, color: p.onTile, strokeWidth: 2),
      ),
    );
    return Semantics(
      button: true,
      label: soon
          ? l.homeSoonItemSemantics(story.label)
          : story.seen
          ? l.homeStorySeenSemantics(story.label)
          : l.homeStorySemantics(story.label),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => context.push(soon ? Routes.comingSoon : Routes.story(story.id)),
        child: SizedBox(
          width: pitch,
          child: Column(
            children: [
              if (soon)
                Stack(
                  alignment: Alignment.bottomCenter,
                  clipBehavior: Clip.none,
                  children: [ring, const Positioned(bottom: -HomeSoonPill.overhang, child: HomeSoonPill())],
                )
              else
                ring,
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _labelMaxWidth),
                  child: Text(
                    story.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    textWidthBasis: TextWidthBasis.longestLine,
                    style: AppTypography.body(12, color: p.ink),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
