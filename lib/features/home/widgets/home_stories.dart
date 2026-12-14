import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_items.dart';
import '../../../l10n/l10n.dart';
import '../home_links.dart';
import 'home_icons.dart';

/// Hikâye halkaları: izlenmemiş → yeşil-turkuaz-mor gradyan, izlenmiş → çizgi rengi. Açılan halka akış yenilenmeden
/// izlenmiş görünür.
class HomeStories extends StatefulWidget {
  const HomeStories({super.key, required this.stories});

  final List<HomeStory> stories;

  @override
  State<HomeStories> createState() => _HomeStoriesState();
}

class _HomeStoriesState extends State<HomeStories> {
  final _opened = <String>{};

  void _open(HomeStory story) {
    setState(() => _opened.add(story.id));
    context.push(Routes.story(story.id));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Semantics(
      container: true,
      label: l.homeStoriesSemantics,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        // Halkalar tasarımdaki yerinde (ilki 20 px'te, aralık 14): her halka kendi sütununun ortasında.
        padding: const EdgeInsets.fromLTRB(20 - _StoryRing.gap / 2, 18, 20 - _StoryRing.gap / 2, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in widget.stories)
              _StoryRing(story: s.seen || !_opened.contains(s.id) ? s : s.copyWith(seen: true), onTap: () => _open(s)),
          ],
        ),
      ),
    );
  }
}

class _StoryRing extends StatelessWidget {
  const _StoryRing({required this.story, required this.onTap});

  final HomeStory story;
  final VoidCallback onTap;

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
      label: story.seen ? l.homeStorySeenSemantics(story.label) : l.homeStorySemantics(story.label),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: pitch,
          child: Column(
            children: [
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
