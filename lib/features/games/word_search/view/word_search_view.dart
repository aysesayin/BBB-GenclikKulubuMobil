import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/daily_tour_store.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameTextX;
import '../data/hunt_puzzle.dart';
import '../view_model/word_search_view_model.dart';
import '../widgets/hunt_grid.dart';
import '../widgets/hunt_header.dart';
import '../widgets/hunt_result.dart';
import '../widgets/hunt_style.dart' show huntDragIcon;
import '../widgets/hunt_word_list.dart';

/// Kelime Avı — oyun çerçevesinde ([GameScaffold]) tam ekran. Üstte günün teması, bulunan x/7, süre ve İpucu; ortada
/// 8×8 harf ızgarası (parmakla düz çizgi çekilir ya da ilk ve son harfe dokunulur); altta aranan kelimeler. Bulunan
/// kelime ızgarada renkli kapsülle kalır, listede ✓ ve üstü çizili olur. Hepsi bulununca ortak sonuç paneli.
///
/// "Doğru" şartı (en çok kaç ipucu) panelden: [GameSettingsController] (kayıtlı değilse varsayılan). Oyun bugünün
/// turundaysa İpucu düğmesinin altında küçük satır ("2 ipucu tur için güvenli"); şart aşılıp bulmaca bitince sonuç
/// ekranı oyunu kutlar, altında nedenini nazikçe söyler.
class WordSearchView extends StatelessWidget {
  const WordSearchView({
    super.key,
    this.game,
    this.repository,
    this.store,
    this.hintDuration = const Duration(seconds: 3),
    this.clock,
  });

  /// Katalogdaki oyun (derin bağlantıda null).
  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  /// İpucu vurgusunun süresi.
  final Duration hintDuration;

  /// Saat (testte sabit gün); verilmezse gerçek saat.
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return ChangeNotifierProvider(
      create: (_) => WordSearchViewModel(
        repository ?? sl<GamesRepository>(),
        store ?? sl<CacheStore>(),
        language: language,
        hintDuration: hintDuration,
        clock: clock,
        threshold: sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(GameIds.wordSearch) : null,
      ),
      child: _Body(game: game, store: store),
    );
  }
}

/// Oyun bugünün Günün Turu'nda mı (tur kayıtlı değilse — testlerde — hayır): şart satırı ve notun metni buna göre.
bool _inTodaysTour() => sl.isRegistered<DailyTourController>() && (sl<DailyTourController>().today?.contains(GameIds.wordSearch) ?? false);

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  AppLifecycleListener? _lifecycle;

  WordSearchViewModel get _vm => context.read<WordSearchViewModel>();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () => mounted ? _vm.pause() : null,
      onResume: () {
        if (!mounted) return;
        _vm
          ..checkDay()
          ..resume();
      },
    );
    // İlk açılışta bir kez "Nasıl oynanır?" (okunurken süre işlemez).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final intro = GameIntro.maybeShowOnce(
        context,
        gameId: GameIds.wordSearch,
        title: _title(context),
        steps: _steps(context),
        store: widget.store,
      );
      unawaited(_withPause(intro));
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _withPause(Future<Object?> sheet) async {
    final vm = _vm..pause();
    await sheet;
    if (mounted) vm.resume();
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameWordSearch;

  List<GameIntroStep> _steps(BuildContext context) {
    final l = context.l10n;
    return [
      GameIntroStep(icon: GameIcons.wordSearch, text: l.gameHuntIntro1(_vm.total)),
      GameIntroStep(icon: huntDragIcon, text: l.gameHuntIntro2),
      GameIntroStep(icon: AppIcons.sparkle, text: l.gameHuntIntro3),
    ];
  }

  void _help() => unawaited(_withPause(GameIntro.show(context, title: _title(context), steps: _steps(context))));

  void _onSelect(HuntCell from, HuntCell to) => _feedback(_vm.select(from, to), from, to);

  void _onTapCell(HuntCell c) {
    final vm = _vm;
    final before = vm.anchor;
    final pick = vm.tapCell(c);
    if (pick != null) return _feedback(pick, before ?? c, c);
    final anchor = vm.anchor;
    context.announce(
      anchor == null ? context.l10n.gameHuntStartCleared : context.l10n.gameHuntStart(vm.puzzle.letterAt(anchor)),
    );
  }

  /// Seçimin titreşimi ve ekran okuyucu duyurusu (sallanma `misses` değişince kendiliğinden).
  void _feedback(HuntPick pick, HuntCell a, HuntCell b) {
    final vm = _vm;
    final l = context.l10n;
    final word = vm.placements.where((p) => p.matches(a, b)).map((p) => p.word).firstOrNull ?? '';
    switch (pick) {
      case HuntPick.found:
        if (vm.finished && vm.finishedNow) {
          GameFeedback.win();
        } else {
          GameFeedback.correct();
        }
        context.announce(l.gameHuntFoundWord(word, vm.foundCount, vm.total));
      case HuntPick.already:
        GameFeedback.tap();
        context.announce(l.gameHuntAlready(word));
      case HuntPick.wrong:
        GameFeedback.wrong();
        context.announce(l.gameHuntWrong);
      case HuntPick.invalid:
        break;
    }
  }

  void _hint() {
    final h = _vm.hint();
    if (h == null) return;
    GameFeedback.tap();
    context.announce(context.l10n.gameHuntHintShown(_vm.puzzle.letterAt(h.start), h.start.row + 1, h.start.col + 1));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<WordSearchViewModel>();
    final done = vm.finished;
    final inTour = _inTodaysTour();
    return GameScaffold(
      title: _title(context),
      subtitle: dayLabelOf(vm.day, context.l10n.localeName),
      onHelp: _help,
      overlay: IgnorePointer(child: CelebrationOverlay(play: done && vm.finishedNow, haptic: false)),
      // Izgara geniş olsun diye oyunda kenar boşluğu dar; başlık ve liste kendi iç boşluğuyla hizalanır.
      padding: done ? null : const EdgeInsets.fromLTRB(12, 8, 12, 24),
      body: done
          ? HuntResult(vm: vm, game: widget.game, inTour: inTour)
          : _Playing(vm: vm, inTour: inTour, onSelect: _onSelect, onTapCell: _onTapCell, onHint: _hint),
    );
  }
}

class _Playing extends StatelessWidget {
  const _Playing({required this.vm, required this.inTour, required this.onSelect, required this.onTapCell, required this.onHint});

  final WordSearchViewModel vm;
  final bool inTour;
  final void Function(HuntCell, HuntCell) onSelect;
  final ValueChanged<HuntCell> onTapCell;
  final VoidCallback onHint;

  @override
  Widget build(BuildContext context) {
    final found = {...vm.found};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: HuntHeader(vm: vm, onHint: onHint, onTick: vm.checkDay, inTour: inTour),
        ),
        const SizedBox(height: 16),
        GameShake(
          trigger: vm.misses,
          child: HuntGrid(
            puzzle: vm.puzzle,
            found: found,
            anchor: vm.anchor,
            hint: vm.hintCell,
            hintSerial: vm.hintSerial,
            onSelect: onSelect,
            onTapCell: onTapCell,
          ),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: HuntWordList(placements: vm.placements, found: found),
        ),
      ],
    );
  }
}
