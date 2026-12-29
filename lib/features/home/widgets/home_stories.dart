import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../data/models/home/home_items.dart';
import '../../../l10n/l10n.dart';
import '../../stories/story_events.dart';
import 'home_story_ring.dart';

/// Hikâye halkaları (tasarım A, 15 Ara 2026): canlıda kaynak başına bir halka (Fırsatlar, Etkinlikler, Kayıt açık,
/// Haberler, Duyurular; boş sütunda Merkezler); halka segment sayısı kadar dilimli, görülmemiş dilim kaynağın renginde (bkz. [HomeStoryRing]). Altında
/// kaynağın adı ve "N yeni" çipi ya da "İzlendi". En çok [columns] halka ekran genişliğine eşit sütunlarla yayılır;
/// daha fazlası (eski tek hikâye akışı) aynı aralıkla yatay kayar. Görüntüleyicide ekrana gelen segmentler
/// ([StoryEvents]) akış yenilenmeden görülmüş çizilir.
class HomeStories extends StatefulWidget {
  const HomeStories({super.key, required this.stories});

  final List<HomeStory> stories;

  /// Ekrana yayılan sütun sayısı (dört kaynak).
  static const columns = 4;

  /// Yan boşluk ve en büyük halka (393 px'te sütun 92, halka 80).
  static const side = 12.0, ringSize = 80.0;

  /// Eşit sütunun genişliği ve sütun genişliğine sığan halka.
  static double columnWidth(double width) => (width - 2 * side) / columns;
  static double ringOf(double pitch) => (pitch - 12).clamp(56.0, ringSize);

  static const padding = EdgeInsets.fromLTRB(side, 18, side, 4);

  @override
  State<HomeStories> createState() => _HomeStoriesState();
}

class _HomeStoriesState extends State<HomeStories> {
  /// Bu akışta görüntüleyicide ekrana gelen segmentler (hikâye kimliği → sıra).
  final _viewed = <String, Set<int>>{};

  @override
  void initState() {
    super.initState();
    StoryEvents.viewed.addListener(_onViewed);
  }

  @override
  void didUpdateWidget(HomeStories old) {
    super.didUpdateWidget(old);
    // Yenilenen akış görülme durumunu kendisi taşır.
    if (!listEquals(old.stories, widget.stories)) _viewed.clear();
  }

  @override
  void dispose() {
    StoryEvents.viewed.removeListener(_onViewed);
    super.dispose();
  }

  void _onViewed() {
    final e = StoryEvents.viewed.value;
    if (e != null && mounted && (_viewed[e.storyId] ??= {}).add(e.index)) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final stories = [for (final s in widget.stories) s.withViewed(_viewed[s.id] ?? const {})];
    return Semantics(
      container: true,
      label: l.homeStoriesSemantics,
      child: LayoutBuilder(
        builder: (context, c) {
          final spread = stories.length <= HomeStories.columns;
          final pitch = spread ? HomeStories.columnWidth(c.maxWidth) : 92.0;
          final ring = HomeStories.ringOf(pitch);
          final row = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in stories)
                SizedBox(
                  width: pitch,
                  child: _StoryItem(story: s, ringSize: ring, onTap: () => context.push(Routes.story(s.id))),
                ),
            ],
          );
          return spread
              ? Padding(padding: HomeStories.padding, child: row)
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  padding: HomeStories.padding,
                  child: row,
                );
        },
      ),
    );
  }
}

/// Hikâyeler geç kalınca yerlerini tutan iskelet: [HomeStories] ile aynı sütun, halka ve yükseklik.
class HomeStoriesSkeleton extends StatelessWidget {
  const HomeStoriesSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Shimmer(
    child: LayoutBuilder(
      builder: (context, c) {
        final pitch = HomeStories.columnWidth(c.maxWidth);
        final ring = HomeStories.ringOf(pitch);
        return Padding(
          padding: HomeStories.padding,
          child: Row(
            children: [
              for (var i = 0; i < HomeStories.columns; i++)
                SizedBox(
                  width: pitch,
                  child: Column(
                    children: [
                      SkeletonBox(width: ring, height: ring, circle: true),
                      const SizedBox(height: 7),
                      const SkeletonBox(width: 60, height: 12, radius: 6),
                      const SizedBox(height: 7),
                      const SkeletonBox(width: 44, radius: 8),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

class _StoryItem extends StatelessWidget {
  const _StoryItem({required this.story, required this.ringSize, required this.onTap});

  final HomeStory story;
  final double ringSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final name = _groupName(l, story.kind);
    final unseen = story.unseen;
    final String semantics;
    if (name == null) {
      semantics = story.seen ? l.homeStorySeenSemantics(story.label) : l.homeStorySemantics(story.label);
    } else {
      semantics = unseen == 0
          ? l.storyGroupSeenSemantics(name, story.segments)
          : l.storyGroupSemantics(name, story.segments, unseen);
    }
    // Pressable: klavyeyle odaklanır, dokunma eylemi düğümde kalır (WCAG 2.1.1 / 4.1.2).
    return Pressable(
      onTap: onTap,
      semanticLabel: semantics,
      scale: PressScale.small,
      overlay: false,
      child: ExcludeSemantics(
        child: Column(
          children: [
            HomeStoryRing(story: story, size: ringSize),
            const SizedBox(height: 4),
            if (name == null)
              // Eski tek hikâye: ad iki satıra kadar, sütundan taşmaz.
              Text(
                story.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTypography.body(12, weight: FontWeight.w600, color: p.ink, height: 16 / 12),
              )
            else ...[
              _Fit(Text(name, maxLines: 1, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink, height: 18 / 13))),
              const SizedBox(height: 4),
              _Fit(
                unseen == 0
                    ? Text(l.storyGroupSeen, style: AppTypography.body(11, color: p.mut, height: 16 / 11))
                    : DecoratedBox(
                        decoration: BoxDecoration(color: p.cta, borderRadius: BorderRadius.circular(8)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          child: Text(
                            l.storyGroupNew(unseen),
                            style: AppTypography.body(11, weight: FontWeight.w900, color: p.onCta, height: 16 / 11),
                          ),
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String? _groupName(AppLocalizations l, String kind) => switch (kind) {
    'opportunity' => l.storyGroupOpportunities,
    'event' => l.storyGroupEvents,
    'news' => l.storyGroupNews,
    'announcement' => l.storyGroupAnnouncements,
    'registration' => l.storyGroupRegistrations,
    'free' => l.storyGroupFree,
    'lesson' => l.storyGroupLesson,
    'waitlist' => l.storyGroupWaitlist,
    'claim' => l.storyGroupClaims,
    _ => null,
  };
}

/// Sütuna sığmayan ad ya da çip (dar ekran, büyük yazı) satır atlamadan küçülür.
class _Fit extends StatelessWidget {
  const _Fit(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, child: child);
}
