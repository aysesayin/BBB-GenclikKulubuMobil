import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../l10n/l10n.dart';
import '../data/group_bank.dart';
import '../view_model/groups_view_model.dart';
import 'word_tile.dart';

/// Grup rengi zorluğa göre: sarı, yeşil, mavi, pembe.
Color groupColor(AppPalette p, int level) => switch (level) {
  0 => p.tile6,
  1 => p.tile2,
  2 => p.tile3,
  _ => p.tile1,
};

/// Karolar ve şeritler arası boşluk.
const groupsGap = 8.0;

/// Bulunan grup şeridi: grubun renginde zemin, üstte aralıklı büyük harfle grup adı, altında dört kelime ve zorluğu
/// gösteren küçük noktalar (1–4 dolu; renk görmeyen de ayırt etsin).
class GroupBand extends StatelessWidget {
  const GroupBand({super.key, required this.group});

  final PuzzleGroup group;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final level = group.category.level;
    return Semantics(
      container: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
        decoration: BoxDecoration(color: groupColor(p, level), borderRadius: BorderRadius.circular(WordTile.radius)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.upper(group.category.title(l.localeName)),
              textAlign: TextAlign.center,
              style: AppTypography.body(13, weight: FontWeight.w900, color: p.onTile, height: 1.25).copyWith(letterSpacing: .6),
            ),
            const SizedBox(height: 3),
            Text(
              group.words.join(', '),
              textAlign: TextAlign.center,
              style: AppTypography.body(15, weight: FontWeight.w700, color: p.onTile, height: 1.3),
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < GroupBank.groupCount; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= level ? p.onTile : null,
                        border: Border.all(color: p.onTile, width: 1.2),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Az önce açılan grubun şeridi: kalkık karoların yerinde belirir ve hafifçe yerine oturur.
class GroupBandSettle extends StatelessWidget {
  const GroupBandSettle({super.key, required this.settle, required this.child});

  final bool settle;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: settle ? WordTile.liftScale : 1, end: 1),
    duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 260),
    curve: Curves.easeOutCubic,
    builder: (context, s, child) => Transform.scale(scale: s, child: child),
    child: child,
  );
}

/// Sonuç panelindeki gruplar: önce bulunanlar, sonra bulunamayanlar. Kaybedilen an bulunamayanlar sırayla açılır;
/// yeniden açılan bitmiş günde ve "hareketi azalt"ta hepsi hemen görünür.
class GroupResultBands extends StatefulWidget {
  const GroupResultBands({super.key, required this.vm});

  final GroupsViewModel vm;

  @override
  State<GroupResultBands> createState() => _GroupResultBandsState();
}

class _GroupResultBandsState extends State<GroupResultBands> with SingleTickerProviderStateMixin {
  /// Panel belirdikten sonra ilk grubun açılması, gruplar arası aralık ve her grubun belirme süresi (ms).
  static const _lead = 200, _step = 300, _fade = 300;

  late final int _missed = widget.vm.missedGroups.length;
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _lead + math.max(0, _missed - 1) * _step + _fade),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.vm.lost && widget.vm.finishedNow && !context.reduceMotion) {
      unawaited(_reveal.forward());
    } else {
      _reveal.value = 1;
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  /// [i]. bulunamayan grubun şeridi: sırası gelince belirir ve hafifçe yukarı kayar.
  Widget _revealed(int i, Widget child) {
    final total = _reveal.duration!.inMilliseconds;
    final begin = math.min(1.0, (_lead + i * _step) / total);
    final a = _reveal.drive(
      CurveTween(curve: Interval(begin, math.min(1.0, (_lead + i * _step + _fade) / total), curve: Curves.easeOutCubic)),
    );
    return FadeTransition(
      opacity: a,
      child: SlideTransition(position: a.drive(Tween(begin: const Offset(0, .2), end: Offset.zero)), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final missed = vm.missedGroups;
    final bands = [
      for (final g in vm.solvedGroups) GroupBand(group: g),
      for (var i = 0; i < missed.length; i++) _revealed(i, GroupBand(group: missed[i])),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, b) in bands.indexed) ...[if (i > 0) const SizedBox(height: groupsGap), b],
      ],
    );
  }
}
