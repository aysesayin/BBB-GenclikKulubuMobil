import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/group_bank.dart';
import '../view_model/groups_view_model.dart';
import 'glide.dart';
import 'group_band.dart';
import 'groups_controls.dart';
import 'mistake_dots.dart';
import 'word_tile.dart';

/// Alt şeritteki Gönder düğmesinin oyun gövdesine ulaşması (sıçrama ve toplanma animasyonu gövdede).
class GroupsSubmitRelay {
  Future<void> Function()? _submit;

  Future<void> submit() => _submit?.call() ?? Future<void>.value();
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

/// Oyun gövdesi: üstte hata hakkı ve ödül çipleri, bulunan grup şeritleri, 4 sütunlu tahta, uyarı hapı, yan düğmeler.
///
/// Gönderimde seçili dört karo okuma sırasıyla kısa bir sıçrama yapar; tahmin doğruysa karolar ilk sıraya kayıp grubun
/// rengine döner, sonra o sırada renkli şerit belirir ve kalan karolar yerlerine kayar. Yanlışta seçili karolar sallanır,
/// uyarı çıkar ve bir hata noktası boşalır. "Hareketi azalt"ta (Kolay Mod dahil) tahmin hemen işlenir.
///
/// Karoların ekrandaki sırası burada tutulur ([_order]): VM'nin tahtası karıştırılınca ona uyar; grup açılınca yalnız
/// açılan kelimeler çıkar, kalanlar yerinden oynamaz (her biri bir sıra yukarı, şeridin altına).
///
/// Oyun bugünün turundaysa ([inTour]) ve tur şartı oyunun kendi sınırından sıkıysa (panelde 3'ten az hata) çiplerin
/// altında küçük şart satırı ([GameRuleHint]): "Tur için en çok 1 hata"; şart geçilince bunu söyler.
class GroupsPlaying extends StatefulWidget {
  const GroupsPlaying({super.key, required this.vm, required this.reward, required this.relay, this.inTour = false});

  final GroupsViewModel vm;
  final int reward;
  final GroupsSubmitRelay relay;

  /// Oyun bugünün Günün Turu'nda: şart satırı yalnız o zaman.
  final bool inTour;

  @override
  State<GroupsPlaying> createState() => _GroupsPlayingState();
}

class _GroupsPlayingState extends State<GroupsPlaying> with TickerProviderStateMixin {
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
  void didUpdateWidget(GroupsPlaying old) {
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
    final reward = widget.reward;
    return GlideStage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GameStatBar(
            children: [
              MistakeDots(left: vm.mistakesLeft, total: vm.maxMistakes),
              if (reward > 0)
                GameStatChip(
                  icon: AppIcons.gift,
                  color: p.buanFill,
                  value: Fmt.signed(reward),
                  label: l.tabBuan,
                  semanticLabel: l.gameRewardUpTo(Fmt.number(reward)),
                ),
            ],
          ),
          if (widget.inTour && vm.thresholdStricter) ...[
            const SizedBox(height: 10),
            GameRuleHint(
              text: vm.mistakes > vm.threshold ? l.gameGroupsRuleExceeded : l.gameGroupsRuleHint(vm.threshold),
              exceeded: vm.mistakes > vm.threshold,
            ),
          ],
          const SizedBox(height: 16),
          for (final g in vm.solvedGroups) ...[
            GroupBandSettle(key: ValueKey(g.category.id), settle: g.category.id == _popBand, child: GroupBand(group: g)),
            const SizedBox(height: groupsGap),
          ],
          _grid(vm),
          const SizedBox(height: 12),
          GroupsNoticePill(notice: vm.notice, mistakes: vm.mistakes),
          const SizedBox(height: 12),
          GroupsSideButtons(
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

  /// 4 sütunlu tahta. Karo yeri ekrandaki sıradan; yer değişince karo kayarak gider ([Glide]). Karo yüksekliği enin
  /// %80'i; yazı karoya sığdırılır (sözcük bölünmez, gerekirse küçülür).
  Widget _grid(GroupsViewModel vm) => LayoutBuilder(
    builder: (context, c) {
      final p = context.palette;
      const cols = GroupBank.groupSize;
      const gap = groupsGap;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      final h = w * .8;
      final rows = (_order.length / cols).ceil();
      final index = {for (var i = 0; i < _order.length; i++) _order[i]: i};
      final picked = [for (final word in _order) if (vm.isSelected(word)) word];
      final tint = _gatherLevel == null ? null : groupColor(p, _gatherLevel!);
      // Seçili karolar en son çizilir: kalkarken, sıçrarken ve toplanırken komşularının üstünden geçsin.
      final z = [for (final word in _order) if (!vm.isSelected(word)) word, ...picked];
      return SizedBox(
        height: rows == 0 ? 0 : rows * h + (rows - 1) * gap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final word in z)
              Positioned(
                key: ValueKey(word),
                left: index[word]! % cols * (w + gap),
                top: index[word]! ~/ cols * (h + gap),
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
