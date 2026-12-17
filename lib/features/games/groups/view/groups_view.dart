import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameRewardX, GameTextX;
import '../../widgets/tour_next_button.dart';
import '../data/group_bank.dart';
import '../view_model/groups_view_model.dart';
import '../widgets/glide.dart';
import '../widgets/mistake_dots.dart';
import '../widgets/word_tile.dart';

export '../widgets/word_tile.dart' show twoLines;

/// Dörtlü Bul — ortak oyun çerçevesinde ([GameScaffold]). Bulunan gruplar üstte renkli şerit, altta 4 sütun kelime,
/// hata hakkı ve yan düğmeler; Gönder alt şeritte. Bitince ortak sonuç paneli ([GameResultPanel]).
class GroupsView extends StatelessWidget {
  const GroupsView({super.key, this.game, this.repository, this.store});

  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => GroupsViewModel(repository ?? sl<GamesRepository>(), store ?? sl<CacheStore>()),
    child: _Body(game: game, store: store),
  );
}

/// Grup rengi zorluğa göre: sarı, yeşil, mavi, pembe.
Color groupColor(AppPalette p, int level) => switch (level) {
  0 => p.tile6,
  1 => p.tile2,
  2 => p.tile3,
  _ => p.tile1,
};

/// Karolar ve şeritler arası boşluk.
const _gap = 8.0;

/// Alt şeritteki Gönder düğmesinin oyun gövdesine ulaşması (sıçrama ve toplanma animasyonu gövdede).
class _SubmitRelay {
  Future<void> Function()? _submit;

  Future<void> submit() => _submit?.call() ?? Future<void>.value();
}

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  AppLifecycleListener? _lifecycle;
  final _relay = _SubmitRelay();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => mounted ? context.read<GroupsViewModel>().checkDay() : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(context, gameId: GameIds.groups, title: _title(context), steps: _steps(context), store: widget.store),
      );
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameGroups;

  /// "Nasıl oynanır?": ilk açılışta bir kez, sonra "?" düğmesiyle.
  List<GameIntroStep> _steps(BuildContext context) {
    final l = context.l10n;
    return [
      GameIntroStep(icon: GameIcons.groups, text: l.gameGroupsIntro1),
      GameIntroStep(icon: AppIcons.check, text: l.gameGroupsIntro2),
      GameIntroStep(icon: AppIcons.heart, text: l.gameGroupsIntro3, example: const _LevelSwatches()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<GroupsViewModel>();
    return GameScaffold(
      title: _title(context),
      subtitle: dayLabelOf(vm.day, l.localeName),
      onHelp: () => GameIntro.show(context, title: _title(context), steps: _steps(context)),
      overlay: IgnorePointer(child: CelebrationOverlay(play: vm.finishedNow && vm.won, haptic: false)),
      bottomBar: vm.finished
          ? null
          : AppButton(label: l.gameGroupsSubmit, onPressed: vm.canSubmit ? () => unawaited(_relay.submit()) : null),
      body: vm.finished ? _result(context, vm) : _Playing(vm: vm, reward: widget.game?.earnableReward ?? 0, relay: _relay),
    );
  }

  Widget _result(BuildContext context, GroupsViewModel vm) {
    final l = context.l10n;
    const size = GroupBank.groupCount;
    final found = vm.solvedGroups.length;
    return GameResultPanel(
      success: vm.won,
      headline: vm.won ? l.gameFrameWon : l.gameFrameTryTomorrow,
      caption: vm.won ? l.gameGroupsWonBody(vm.mistakes) : l.gameGroupsLostBody,
      stats: [
        GameStat(label: l.gameFrameStatCorrect, value: '$found/$size', countTo: found, format: (n) => '$n/$size'),
        GameStat(label: l.gameFrameStatMistakes, value: '${vm.mistakes}', countTo: vm.mistakes),
        GameStat.time(label: l.gameFrameStatTime, value: vm.duration),
      ],
      preview: _ResultBands(vm: vm),
      next: const TourNextButton(gameId: GameIds.groups),
      shareText: l.gameGroupsShareText(dayLabelOf(vm.day, l.localeName), vm.shareGrid),
      game: widget.game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
      nextAt: vm.nextPuzzleAt,
      clock: () => vm.now,
      onNextDay: vm.checkDay,
    );
  }
}

/// Tanıtımdaki zorluk renkleri: kolaydan (sarı) zora (pembe) dört küçük şerit.
class _LevelSwatches extends StatelessWidget {
  const _LevelSwatches();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < GroupBank.groupCount; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Container(
              width: 28,
              height: 12,
              decoration: BoxDecoration(color: groupColor(p, i), borderRadius: BorderRadius.circular(4)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Bulunan grup şeridi: renkli zemin, grup adı ve dört kelime.
class GroupBand extends StatelessWidget {
  const GroupBand({super.key, required this.group});

  final PuzzleGroup group;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: groupColor(p, group.category.level),
          borderRadius: BorderRadius.circular(WordTile.radius),
        ),
        child: Column(
          children: [
            Text(
              trUpper(group.category.title(l.localeName)),
              textAlign: TextAlign.center,
              style: AppTypography.body(14, weight: FontWeight.w900, color: p.onTile),
            ),
            const SizedBox(height: 3),
            Text(
              group.words.join(', '),
              textAlign: TextAlign.center,
              style: AppTypography.body(14, color: p.onTile, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seçili dört kelimeyi ilk sıraya toplar: ilk sıradaki öteki kelimeler boşalan yerlere geçer, gerisi yerinde kalır.
List<String> _gatherFirstRow(List<String> order, Set<String> picked) {
  const n = GroupBank.groupSize;
  final out = [...order];
  final from = [for (var i = n; i < out.length; i++) if (picked.contains(out[i])) i];
  final to = [for (var i = 0; i < math.min(n, out.length); i++) if (!picked.contains(out[i])) i];
  for (var k = 0; k < math.min(from.length, to.length); k++) {
    final w = out[to[k]];
    out[to[k]] = out[from[k]];
    out[from[k]] = w;
  }
  return out;
}

/// [sub], [list]in sırası bozulmadan bazı öğeleri çıkarılmış hâli mi?
bool _isSubsequence(List<String> sub, List<String> list) {
  var i = 0;
  for (final w in list) {
    if (i < sub.length && sub[i] == w) i++;
  }
  return i == sub.length;
}

class _Playing extends StatefulWidget {
  const _Playing({required this.vm, required this.reward, required this.relay});

  final GroupsViewModel vm;
  final int reward;
  final _SubmitRelay relay;

  @override
  State<_Playing> createState() => _PlayingState();
}

/// Oyun gövdesi. Gönderimde seçili dört karo okuma sırasıyla kısa bir sıçrama yapar; tahmin doğruysa karolar ilk sıraya
/// kayıp grubun rengine döner, sonra o sırada renkli şerit belirir ve kalan karolar yerlerine kayar. Yanlışta seçili
/// karolar sallanır, uyarı yazısı çıkar ve bir hata noktası boşalır. "Hareketi azalt"ta (Kolay Mod dahil) tahmin hemen
/// işlenir.
///
/// Karoların ekrandaki sırası burada tutulur ([_order]): VM'nin tahtası karıştırılınca ona uyar; grup açılınca yalnız
/// açılan kelimeler çıkar, kalanlar yerinden oynamaz (her biri bir sıra yukarı, şeridin altına).
class _PlayingState extends State<_Playing> with TickerProviderStateMixin {
  static const _hopDuration = Duration(milliseconds: 340);

  /// Her karonun sıçraması sürenin bu kadarı; karolar arası gecikme [_hopStagger].
  static const _hopSpan = .55, _hopStagger = .15;

  late final AnimationController _hop;
  late final List<CurvedAnimation> _hops;

  /// Doğru grubun ilk sıraya toplanma süresi (karoların kayması kadar).
  late final AnimationController _gather;

  late List<String> _vmBoard = widget.vm.board;
  late List<String> _order = [..._vmBoard];

  /// Gönderim animasyonu sürüyor: dokunuşlar yok sayılır (düğmeler görünüşte değişmez).
  bool _busy = false;

  /// Toplanan grubun zorluğu (karolar bu renge döner).
  int? _gatherLevel;

  /// Az önce açılan grup: şeridi karoların yerinde hafifçe yerine oturur.
  String? _popBand;

  /// Yanlış tahmin sayacı ve her kelimenin son yer aldığı yanlış tahmin: yalnız o tahminin karoları sallanır.
  int _wrongTick = 0;
  final Map<String, int> _shakeOf = {};

  @override
  void initState() {
    super.initState();
    _hop = AnimationController(vsync: this, duration: _hopDuration);
    _hops = [
      for (var i = 0; i < GroupBank.groupSize; i++)
        CurvedAnimation(
          parent: _hop,
          curve: Interval(i * _hopStagger, i * _hopStagger + _hopSpan, curve: Curves.easeInOut),
        ),
    ];
    _gather = AnimationController(vsync: this, duration: Glide.glideDuration);
    widget.relay._submit = submit;
  }

  @override
  void didUpdateWidget(_Playing old) {
    super.didUpdateWidget(old);
    if (!identical(old.relay, widget.relay)) {
      if (old.relay._submit == submit) old.relay._submit = null;
      widget.relay._submit = submit;
    }
  }

  @override
  void dispose() {
    if (widget.relay._submit == submit) widget.relay._submit = null;
    for (final h in _hops) {
      h.dispose();
    }
    _hop.dispose();
    _gather.dispose();
    super.dispose();
  }

  /// VM'nin tahtası değiştiyse ekrandaki sırayı uydurur.
  void _syncOrder() {
    final board = widget.vm.board;
    if (listEquals(board, _vmBoard)) return;
    final opened = board.length < _vmBoard.length && _isSubsequence(board, _vmBoard);
    _order = opened ? [for (final w in _order) if (board.contains(w)) w] : [...board];
    _vmBoard = board;
  }

  /// Gönder: sıçrama, doğruysa toplanma, sonra tahmin.
  Future<void> submit() async {
    final vm = widget.vm;
    if (_busy || !vm.canSubmit) return;
    if (context.reduceMotion || vm.selectionTried) return _commit();
    final group = vm.selectedGroup;
    setState(() => _busy = true);
    try {
      await _hop.forward(from: 0).orCancel;
      if (group != null && mounted) {
        setState(() {
          _gatherLevel = vm.puzzle.groups[group].category.level;
          _order = _gatherFirstRow(_order, vm.selected.toSet());
        });
        await _gather.forward(from: 0).orCancel;
      }
    } on TickerCanceled {
      return; // ekran kapandı
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _gatherLevel = null;
      if (group != null) _popBand = vm.puzzle.groups[group].category.id;
    });
    await _commit();
  }

  /// Tahmini VM'ye işler; sonucun titreşimi, yanlışta seçili karoların sallanması.
  Future<void> _commit() {
    final vm = widget.vm;
    final mistakes = vm.mistakes;
    final solved = vm.solvedGroups.length;
    final picked = vm.selected;
    // VM'nin durumu bu satırda değişir; kayıt ve sonucun gönderimi sonra.
    final done = vm.submitGuess();
    if (vm.mistakes > mistakes) {
      GameFeedback.wrong();
      setState(() {
        _wrongTick++;
        for (final w in picked) {
          _shakeOf[w] = _wrongTick;
        }
      });
    } else if (vm.finishedNow && vm.won) {
      GameFeedback.win();
    } else if (vm.solvedGroups.length > solved) {
      GameFeedback.correct();
    }
    return done;
  }

  @override
  Widget build(BuildContext context) {
    _syncOrder();
    final vm = widget.vm;
    final p = context.palette;
    final l = context.l10n;
    final reduce = context.reduceMotion;
    final notice = switch (vm.notice) {
      GroupsNotice.oneAway => l.gameGroupsOneAway,
      GroupsNotice.alreadyTried => l.gameGroupsAlreadyTried,
      GroupsNotice.wrong => l.gameGroupsWrong,
      null => null,
    };
    return GlideStage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.reward > 0) ...[
            Text(
              l.gameRewardUpTo(Fmt.number(widget.reward)),
              textAlign: TextAlign.center,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.accentText),
            ),
            const SizedBox(height: 8),
          ],
          for (final g in vm.solvedGroups) ...[
            _BandSettle(key: ValueKey(g.category.id), settle: g.category.id == _popBand, child: GroupBand(group: g)),
            const SizedBox(height: _gap),
          ],
          _grid(vm),
          const SizedBox(height: 14),
          // En az bir satırlık yer: uyarı gelince düğmeler kaymasın; büyük yazıda / iki satırda kesilmesin.
          Semantics(
            liveRegion: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 22),
              child: AnimatedSwitcher(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: a.drive(Tween(begin: const Offset(0, .25), end: Offset.zero)),
                    child: child,
                  ),
                ),
                child: notice == null
                    ? const SizedBox(key: ValueKey('none'), width: double.infinity)
                    : Text(
                        notice,
                        // Aynı uyarı art arda gelse de (iki yanlış) yeniden belirsin.
                        key: ValueKey('${vm.notice}-${vm.mistakes}'),
                        textAlign: TextAlign.center,
                        style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          MistakeDots(left: vm.mistakesLeft, total: vm.maxMistakes),
          const SizedBox(height: 16),
          _SideButtons(
            onShuffle: () {
              if (!_busy) vm.shuffleBoard();
            },
            onClear: vm.selected.isEmpty
                ? null
                : () {
                    if (!_busy) vm.clearSelection();
                  },
          ),
        ],
      ),
    );
  }

  /// 4 sütunlu tahta. Karo yeri ekrandaki sıradan; yer değişince karo kayarak gider ([Glide]).
  Widget _grid(GroupsViewModel vm) => LayoutBuilder(
    builder: (context, c) {
      final p = context.palette;
      const cols = GroupBank.groupSize;
      final w = (c.maxWidth - _gap * (cols - 1)) / cols;
      final h = w * .8;
      final rows = (_order.length / cols).ceil();
      final index = {for (var i = 0; i < _order.length; i++) _order[i]: i};
      final picked = [for (final word in _order) if (vm.isSelected(word)) word];
      final tint = _gatherLevel == null ? null : groupColor(p, _gatherLevel!);
      // Seçili karolar en son çizilir: kalkarken, sıçrarken ve toplanırken komşularının üstünden geçsin.
      final z = [for (final word in _order) if (!vm.isSelected(word)) word, ...picked];
      return SizedBox(
        height: rows == 0 ? 0 : rows * h + (rows - 1) * _gap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final word in z)
              Positioned(
                key: ValueKey(word),
                left: index[word]! % cols * (w + _gap),
                top: index[word]! ~/ cols * (h + _gap),
                width: w,
                height: h,
                child: Glide(
                  // Yalnız son yanlış tahminin karoları sallanır ("hareketi azalt"ta kıpırdamaz).
                  child: GameShake(
                    trigger: _shakeOf[word] ?? 0,
                    child: WordTile(
                      word: word,
                      selected: vm.isSelected(word),
                      tint: vm.isSelected(word) ? tint : null,
                      hop: vm.isSelected(word) ? _hops[picked.indexOf(word)] : null,
                      tapHaptic: !_busy,
                      onTap: () {
                        if (!_busy) vm.toggle(word);
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Az önce açılan grubun şeridi: kalkık karoların yerinde belirir ve hafifçe yerine oturur.
class _BandSettle extends StatelessWidget {
  const _BandSettle({super.key, required this.settle, required this.child});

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

/// Karıştır / Seçimi kaldır. Yan yana sığmıyorsa (dar ekran, büyük yazı) alt alta.
class _SideButtons extends StatelessWidget {
  const _SideButtons({required this.onShuffle, required this.onClear});

  final VoidCallback onShuffle;
  final VoidCallback? onClear;

  static const _space = 10.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final shuffle = AppButton(
      label: l.gameGroupsShuffle,
      size: AppButtonSize.medium,
      variant: AppButtonVariant.outlineInk,
      onPressed: onShuffle,
    );
    final clear = AppButton(
      label: l.gameGroupsClear,
      size: AppButtonSize.medium,
      variant: AppButtonVariant.outlineInk,
      onPressed: onClear,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final scaler = MediaQuery.textScalerOf(context);
        final dir = Directionality.of(context);
        double widthOf(String s) {
          final tp = TextPainter(
            text: TextSpan(text: s, style: AppTypography.buttonM),
            textDirection: dir,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final w = tp.width;
          tp.dispose();
          return w;
        }

        // Düğme içi dolgu (2 × 8) ve çerçeve (2 × 2), biraz da pay.
        const chrome = 8 * 2 + 2 * 2 + 8;
        final half = (c.maxWidth - _space) / 2;
        final fits = math.max(widthOf(l.gameGroupsShuffle), widthOf(l.gameGroupsClear)) + chrome <= half;
        return fits
            ? Row(
                children: [
                  Expanded(child: shuffle),
                  const SizedBox(width: _space),
                  Expanded(child: clear),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [shuffle, const SizedBox(height: _space), clear],
              );
      },
    );
  }
}

/// Sonuç panelindeki gruplar: önce bulunanlar, sonra bulunamayanlar. Kaybedilen an bulunamayanlar sırayla açılır;
/// yeniden açılan bitmiş günde ve "hareketi azalt"ta hepsi hemen görünür.
class _ResultBands extends StatefulWidget {
  const _ResultBands({required this.vm});

  final GroupsViewModel vm;

  @override
  State<_ResultBands> createState() => _ResultBandsState();
}

class _ResultBandsState extends State<_ResultBands> with SingleTickerProviderStateMixin {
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
        for (final (i, b) in bands.indexed) ...[if (i > 0) const SizedBox(height: _gap), b],
      ],
    );
  }
}
