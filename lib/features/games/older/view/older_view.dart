import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameRewardX, GameTextX;
import '../../widgets/tour_next_button.dart';
import '../data/landmarks.dart';
import '../view_model/older_view_model.dart';

/// Hangisi Daha Eski? — oyun çerçevesinde ([GameScaffold]) tam ekran. Üstte seri, ortada iki kart (üstteki yılı açık,
/// alttaki gizli); kişi eskisine dokunur. Gizli yıl kutusu döner ve yıl sayarak açılır; sonra eskisi yeşil, yanlışta
/// seçilen kırmızı olur (sallanır) ve seri artar. Doğruysa alttaki kart üste kayar, yenisi yandan gelir. Bitince ortak
/// sonuç paneli ([GameResultPanel]): seri, en iyi, süre, son sorunun iki kartı, Günün Turu düğmesi, paylaşım, puan
/// satırı ve yeni sıralamaya kalan süre. "Hareketi azalt"ta (Kolay Mod dahil) her şey son hâliyle hemen gelir.
class OlderView extends StatelessWidget {
  const OlderView({super.key, this.game, this.repository, this.store});

  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => OlderViewModel(repository ?? sl<GamesRepository>(), store ?? sl<CacheStore>()),
    child: _Body(game: game, store: store),
  );
}

/// Kart ikonu (24×24).
String landmarkIcon(LandmarkKind kind) => switch (kind) {
  LandmarkKind.mosque => GameIcons.symbols[3],
  LandmarkKind.han => 'M3 21V9l9-6 9 6v12M3 21h18M9 21v-6h6v6M7 11h2M15 11h2',
  LandmarkKind.tower => 'M8 21V7l4-4 4 4v14M6 21h12M12 9a2 2 0 1 0 0 4 2 2 0 1 0 0-4z',
  LandmarkKind.monument => 'M10 21V8l2-5 2 5v13M7 21h10M8 17h8',
  LandmarkKind.culture || LandmarkKind.museum => 'M3 9l9-5 9 5M4 9h16M5 9v9M9.5 9v9M14.5 9v9M19 9v9M3 21h18M4 18h16',
  LandmarkKind.factory => 'M3 21V11l5 3v-3l5 3V7l8-3v17zM3 21h18M17 9v2',
  LandmarkKind.park => 'M12 21v-6M12 15a5 5 0 0 0 5-5 5 5 0 0 0-5-7 5 5 0 0 0-5 7 5 5 0 0 0 5 5zM8 21h8',
  LandmarkKind.cableCar => GameIcons.symbols[4],
  LandmarkKind.rail =>
    'M6 4h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM4 11h16M8 18l-2 3M16 18l2 3M8 15h.01M16 15h.01',
  LandmarkKind.stadium => 'M3 10c0-2.8 4-5 9-5s9 2.2 9 5v4c0 2.8-4 5-9 5s-9-2.2-9-5zM3 10c0 2.8 4 5 9 5s9-2.2 9-5',
};

String landmarkEvent(AppLocalizations l, LandmarkEvent e) => switch (e) {
  LandmarkEvent.built => l.gameOlderBuilt,
  LandmarkEvent.opened => l.gameOlderOpened,
  LandmarkEvent.museum => l.gameOlderMuseum,
  LandmarkEvent.declared => l.gameOlderDeclared,
};

/// "Nasıl oynanır?" adımları: ilk açılış tanıtımı ve "?" düğmesi.
List<GameIntroStep> _introSteps(AppLocalizations l) => [
  GameIntroStep(icon: landmarkIcon(LandmarkKind.han), text: l.gameOlderIntro1),
  GameIntroStep(icon: AppIcons.calendar, text: l.gameOlderIntro2),
  GameIntroStep(icon: AppIcons.flame, text: l.gameOlderIntro3),
];

/// Kartın rengi çerçevedeki karo tonuyla.
GameSurfaceTone _surfaceTone(OlderPhase tone) => switch (tone) {
  OlderPhase.correct => GameSurfaceTone.correct,
  OlderPhase.wrong => GameSurfaceTone.wrong,
  OlderPhase.asking => GameSurfaceTone.plain,
};

/// İkon karosunun pastel rengi yapı türüne bağlıdır: kart üste kayınca rengi de onunla gider.
Color _tileOf(AppPalette p, LandmarkKind kind) => [p.tile4, p.tile6, p.tile5, p.tile2][kind.index % 4];

/// Gösterimde kartın rengi: eskisi yeşil (doğru cevap), yanlışta seçilen kırmızı, öteki düz.
OlderPhase _toneOf(Landmark x, Landmark a, Landmark b, String? pickedId) {
  if (pickedId == null) return OlderPhase.asking;
  if (x.id == (a.year < b.year ? a : b).id) return OlderPhase.correct;
  return x.id == pickedId ? OlderPhase.wrong : OlderPhase.asking;
}

/// Rengin yumuşak (zemin) ve belirgin (çerçeve, rozet) tonu.
(Color, Color) _toneColors(AppPalette p, OlderPhase tone) => switch (tone) {
  OlderPhase.correct => (p.successSoft, p.success),
  OlderPhase.wrong => (p.errorSoft, p.error),
  OlderPhase.asking => (p.sf, p.line),
};

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  AppLifecycleListener? _lifecycle;
  bool _winSent = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => mounted ? context.read<OlderViewModel>().checkDay() : null);
    // İlk açılışta bir kez "Nasıl oynanır?".
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(context, gameId: GameIds.older, title: _title(context), steps: _introSteps(context.l10n), store: widget.store),
      );
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameOlder;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OlderViewModel>();
    // Son seçimin sonucu (doğru / yanlış, gizli yıl) gösterilirken oyun bitmiş olsa da kartlar ekranda kalır.
    final showResult = vm.finished && !vm.revealing;
    // Kutlama ve kazanma titreşimi yalnız bitiş anında (biten güne yeniden girişte değil).
    final celebrate = showResult && vm.finishedNow && vm.streak >= OlderViewModel.minStreakForReward;
    if (celebrate && !_winSent) {
      _winSent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => GameFeedback.win());
    }
    return GameScaffold(
      title: _title(context),
      subtitle: dayLabelOf(vm.day, context.l10n.localeName),
      onHelp: () => GameIntro.show(context, title: _title(context), steps: _introSteps(context.l10n)),
      overlay: IgnorePointer(child: CelebrationOverlay(play: celebrate, haptic: false)),
      body: showResult ? _Result(vm: vm, game: widget.game) : _Playing(vm: vm, reward: widget.game?.earnableReward ?? 0),
    );
  }
}

/// Seri ve en iyi seri çipleri. Seri artınca seri çipi kısa bir zıplama yapar (hareket azaltılmışsa yapmaz).
class _StreakChips extends StatefulWidget {
  const _StreakChips({required this.streak, required this.best});

  final int streak, best;

  @override
  State<_StreakChips> createState() => _StreakChipsState();
}

class _StreakChipsState extends State<_StreakChips> with SingleTickerProviderStateMixin {
  late final AnimationController _bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.12).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.12, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 60),
  ]).animate(_bump);

  @override
  void didUpdateWidget(_StreakChips old) {
    super.didUpdateWidget(old);
    if (widget.streak > old.streak && !MediaQuery.disableAnimationsOf(context)) _bump.forward(from: 0);
  }

  @override
  void dispose() {
    _bump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    Widget pill(List<Widget> children, {required Color color, Color? border}) => Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: border == null ? null : Border.all(color: border, width: 1.5),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
    final streakText = l.gameOlderStreak(widget.streak);
    final bestText = l.gameOlderBest(widget.best);
    // Tek düğüm: "Seri: 3, En iyi: 5". Doğru / yanlış seçimi soru satırı duyurur.
    return Semantics(
      container: true,
      label: '$streakText, $bestText',
      child: ExcludeSemantics(
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            ScaleTransition(
              scale: _scale,
              child: pill(
                [
                  AppIcon(AppIcons.flame, size: 16, color: p.warning),
                  const SizedBox(width: 6),
                  Flexible(child: Text(streakText, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink))),
                ],
                color: p.sf,
                border: p.line,
              ),
            ),
            pill([Flexible(child: Text(bestText, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)))], color: p.sf2),
          ],
        ),
      ),
    );
  }
}

class _Playing extends StatefulWidget {
  const _Playing({required this.vm, required this.reward});

  final OlderViewModel vm;
  final int reward;

  @override
  State<_Playing> createState() => _PlayingState();
}

/// Oyun alanı ve iki hareketi:
/// - gösterim ([_reveal]): gizli yıl kutusu döner, yıl sayarak açılır, sonra kartlar renklenir ve seri artar;
/// - kayma ([_move], yalnız doğru cevaptan sonra): alttaki kart üste kayar, üstteki sola çıkar, yenisi sağdan gelir.
/// Bu sürelerin toplamı view model'in gösterim süresine ([OlderViewModel.revealDelay]) göre seçildi.
class _PlayingState extends State<_Playing> with TickerProviderStateMixin {
  static const _revealDuration = Duration(milliseconds: 760);
  static const _flipPart = Interval(0, .32, curve: Curves.easeInOut); // ~245 ms
  static const _countPart = Interval(.12, .9, curve: Curves.easeOutCubic); // ~590 ms
  static const _tonePart = Interval(.86, 1, curve: Curves.easeOut); // ~105 ms
  static const _moveDuration = Duration(milliseconds: 340);

  late final AnimationController _reveal = AnimationController(vsync: this, duration: _revealDuration)
    ..addStatusListener(_onReveal);
  late final AnimationController _move = AnimationController(vsync: this, duration: _moveDuration, value: 1);
  final _topSlot = GlobalKey();
  final _bottomSlot = GlobalKey();

  /// Ekrandaki çift ve gösterimi başlamış seçim (view model değişince farkı bulmak için).
  late Landmark _known;
  late Landmark _challenger;
  String? _pickedId;

  /// Kaymada üstten çıkan kart, renkleri ve alttan üste kayan kartın yol aldığı dikey uzaklık.
  Landmark? _leaving;
  OlderPhase _leavingTone = OlderPhase.asking;
  OlderPhase _keptTone = OlderPhase.asking;
  double _rise = 0;

  /// Gösterim bitene kadar çipler eski seriyi gösterir: sonuç yıl açılmadan belli olmasın.
  late int _bestShown;

  @override
  void initState() {
    super.initState();
    final vm = widget.vm;
    _known = vm.known;
    _challenger = vm.challenger;
    // Açılışta gösterim sürüyorsa son hâliyle (titreşim yok: seçim henüz bu ekranda değil).
    if (vm.revealing) _reveal.value = 1;
    _pickedId = vm.picked?.id;
    _bestShown = vm.best;
  }

  @override
  void didUpdateWidget(_Playing old) {
    super.didUpdateWidget(old);
    final vm = widget.vm;
    final still = MediaQuery.disableAnimationsOf(context);
    if (vm.known.id != _known.id || vm.challenger.id != _challenger.id) {
      // Doğru cevaptan sonra alttaki kart üste geçti: eski konumundan kayar (gün değişince çift kaymadan gelir).
      if (vm.known.id == _challenger.id && !still) {
        _rise = _slotDistance();
        _leaving = _known;
        _leavingTone = _toneOf(_known, _known, _challenger, _pickedId);
        _keptTone = _toneOf(_challenger, _known, _challenger, _pickedId);
        _move.forward(from: 0);
      } else {
        _leaving = null;
        _move.value = 1;
      }
      _known = vm.known;
      _challenger = vm.challenger;
      _reveal.value = 0;
    }
    final picked = vm.picked?.id;
    if (picked != _pickedId) {
      _pickedId = picked;
      if (picked != null) {
        if (still) {
          _reveal.value = 1;
        } else {
          _reveal.forward(from: 0);
        }
      }
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    _move.dispose();
    super.dispose();
  }

  /// Sonuç renkle birlikte titreşir (dokunuşta hafif, yıl açılınca doğru / yanlış).
  void _onReveal(AnimationStatus status) {
    if (!status.isCompleted || _pickedId == null || !mounted) return;
    switch (widget.vm.phase) {
      case OlderPhase.correct:
        GameFeedback.correct();
      case OlderPhase.wrong:
        GameFeedback.wrong();
      case OlderPhase.asking:
        break;
    }
  }

  void _pick(Landmark x) {
    // Gösterim ya da kayma sürerken dokunuş yok sayılır (karo basılı görünümü bozulmasın diye düğme pasifleşmez).
    if (widget.vm.revealing || _move.isAnimating) return;
    GameFeedback.tap();
    unawaited(widget.vm.pick(x));
  }

  /// Önceki düzende alt yuvanın üst yuvaya uzaklığı (kayan kart buradan başlar).
  double _slotDistance() {
    final top = _topSlot.currentContext?.findRenderObject();
    final bottom = _bottomSlot.currentContext?.findRenderObject();
    if (top is! RenderBox || bottom is! RenderBox || !top.hasSize || !bottom.hasSize) return 0;
    return bottom.localToGlobal(Offset.zero).dy - top.localToGlobal(Offset.zero).dy;
  }

  /// Sayma başlangıcı: günün en eski yılının yüzyılı (ör. 1300). Her kart aynı yerden sayar, ipucu vermez.
  static int _countFrom(List<Landmark> xs) => xs.map((x) => x.year).reduce(math.min) ~/ 100 * 100;

  // Kaydırma, kenar boşluğu ve en büyük genişlik çerçeveden (GameScaffold).
  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: Listenable.merge([_reveal, _move]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = widget.vm;
    final r = _reveal.value;
    final moving = _move.isAnimating;
    final m = Curves.easeOutCubic.transform(_move.value);
    final toneT = _tonePart.transform(r);
    final holding = vm.phase == OlderPhase.correct && r < 1;
    if (!holding) _bestShown = vm.best;
    final from = _countFrom(vm.sequence);
    // Ekran okuyucuya seçim anında duyurulur (görsel gösterimi beklemez): doğruda yeni seri, yanlışta doğru cevap.
    final announcement = switch (vm.phase) {
      OlderPhase.correct => '${l.gameOlderCorrect} ${l.gameOlderStreak(vm.streak)}',
      OlderPhase.wrong => '${l.gameOlderWrong} ${l.gameOlderAnswer(vm.olderCard.name(l.localeName))}',
      OlderPhase.asking => null,
    };

    Widget card(Landmark x, {required bool hidden}) {
      final revealing = hidden && vm.revealing;
      var tone = _toneOf(x, vm.known, vm.challenger, vm.picked?.id);
      var strength = toneT;
      // Kayan kart rengini yolda bırakır.
      if (moving && x.id == vm.known.id) {
        tone = _keptTone;
        strength = 1 - m;
      }
      final body = _LandmarkCard(
        key: ValueKey(x.id),
        landmark: x,
        showYear: !hidden || vm.revealing,
        flip: hidden ? (revealing ? _flipPart.transform(r) : 0.0) : 1.0,
        year: revealing ? (from + (x.year - from) * _countPart.transform(r)).round() : x.year,
        tone: tone,
        toneStrength: strength,
        onTap: () => _pick(x),
      );
      // Yanlış seçilen kart yılı açılınca sallanır.
      final shake = vm.phase == OlderPhase.wrong && x.id == vm.picked?.id && r >= 1;
      return GameShake(key: ValueKey('shake-${x.id}'), trigger: shake, child: body);
    }

    final leaving = _leaving;
    final top = Stack(
      clipBehavior: Clip.none,
      children: [
        if (moving && leaving != null)
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Opacity(
                  opacity: 1 - const Interval(0, .7).transform(_move.value),
                  child: FractionalTranslation(
                    translation: Offset(-.3 * m, 0),
                    child: _LandmarkCard(landmark: leaving, showYear: true, tone: _leavingTone, interactive: false),
                  ),
                ),
              ),
            ),
          ),
        Transform.translate(offset: Offset(0, moving ? _rise * (1 - m) : 0), child: card(vm.known, hidden: false)),
      ],
    );
    final bottom = Opacity(
      opacity: moving ? m : 1.0,
      child: FractionalTranslation(translation: Offset(moving ? .5 * (1 - m) : 0.0, 0), child: card(vm.challenger, hidden: true)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StreakChips(streak: holding ? vm.streak - 1 : vm.streak, best: _bestShown),
        if (widget.reward > 0) ...[
          const SizedBox(height: 8),
          Text(
            l.gameOlderRewardHint(OlderViewModel.minStreakForReward, Fmt.number(widget.reward)),
            textAlign: TextAlign.center,
            style: AppTypography.body(13, weight: FontWeight.w800, color: p.accentText),
          ),
        ],
        const SizedBox(height: 14),
        _Prompt(
          // Kayarken "Doğru!" yerini yeniden soruya bırakır.
          feedback: vm.phase != OlderPhase.asking ? vm.phase : (moving ? OlderPhase.correct : OlderPhase.asking),
          strength: vm.phase != OlderPhase.asking ? toneT : 1 - m,
          announcement: announcement,
        ),
        const SizedBox(height: 14),
        // Ekranda üstten alta: üst kart, VS, alt kart. Liste ters dizilir ki üst yuva en son çizilsin: alttan kayan
        // kart VS rozetinin ve yeni kartın üstünden geçer.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          verticalDirection: VerticalDirection.up,
          children: [
            KeyedSubtree(key: _bottomSlot, child: bottom),
            const _Versus(),
            KeyedSubtree(key: _topSlot, child: top),
          ],
        ),
      ],
    );
  }
}

/// Soru satırı. Gösterimde yerini aynı boyda "Doğru!" / "Yanlış!" alır; satır yüksekliği değişmez, kartlar oynamaz.
class _Prompt extends StatelessWidget {
  const _Prompt({required this.feedback, required this.strength, this.announcement});

  /// asking → yalnız soru.
  final OlderPhase feedback;

  /// 0 → soru, 1 → sonuç.
  final double strength;

  /// Ekran okuyucuya canlı bölge olarak hemen duyurulan metin; null → sonuç yazısı süs.
  final String? announcement;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final result = switch (feedback) {
      OlderPhase.correct => (l.gameOlderCorrect, p.successText),
      OlderPhase.wrong => (l.gameOlderWrong, p.errorText),
      OlderPhase.asking => null,
    };
    final t = result == null ? 0.0 : strength.clamp(0.0, 1.0);
    final announcement = this.announcement;
    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: 1 - t,
          child: Semantics(
            header: true,
            child: Text(l.gameOlderQuestion, textAlign: TextAlign.center, style: AppTypography.display(26, color: p.ink)),
          ),
        ),
        if (result case (final text, final color))
          Semantics(
            container: announcement != null,
            liveRegion: announcement != null,
            label: announcement,
            child: ExcludeSemantics(
              child: Opacity(
                opacity: t,
                child: Text(text, textAlign: TextAlign.center, style: AppTypography.display(26, color: color)),
              ),
            ),
          ),
      ],
    );
  }
}

/// İki kart arasındaki küçük yuvarlak "VS" rozeti (süs; ekran okuyucu okumaz, yazı boyutuyla büyümez).
class _Versus extends StatelessWidget {
  const _Versus();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 46,
      child: Center(
        child: ExcludeSemantics(
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.sf, shape: BoxShape.circle, border: Border.all(color: p.line, width: 1.5)),
            child: Text('VS', textScaler: TextScaler.noScaling, style: AppTypography.number(11, color: p.mut)),
          ),
        ),
      ),
    );
  }
}

/// Yapı kartı: çerçevenin karosu ([GameSurface]); ikon, ad, olay ve yıl kutusu. Genişse yıl sağda, dar ekranda ya da
/// büyük yazıda adın altında. Renk ([tone], gücü [toneStrength]) yarıyı geçince karo tonu değişir; yıl kutusu gücü
/// izler.
class _LandmarkCard extends StatelessWidget {
  const _LandmarkCard({
    super.key,
    required this.landmark,
    required this.showYear,
    this.flip = 1,
    this.year,
    this.tone = OlderPhase.asking,
    this.toneStrength = 1,
    this.onTap,
    this.interactive = true,
  });

  final Landmark landmark;

  /// Erişilebilirlik etiketi yılı söyler mi (gösterim başlayınca hemen söyler).
  final bool showYear;

  /// Yıl kutusu: 0 → "?" yüzü, 1 → yıl yüzü.
  final double flip;

  /// Yıl yüzünde yazan sayı (sayarken ara değer); null → yapının yılı.
  final int? year;

  final OlderPhase tone;
  final double toneStrength;
  final VoidCallback? onTap;

  /// false → yalnız gösterilir (sonuç ekranı, çıkan kart): düğme değildir.
  final bool interactive;

  static const _iconSize = 44.0;
  static const _platePad = 14.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final name = landmark.name(l.localeName);
    final event = landmarkEvent(l, landmark.event);
    final label = showYear ? l.gameOlderYearOf(name, event, '${landmark.year}') : l.gameOlderYearHidden(name, event);
    final t = tone == OlderPhase.asking ? 0.0 : toneStrength.clamp(0.0, 1.0);
    return GameSurface(
      tone: t >= .5 ? _surfaceTone(tone) : GameSurfaceTone.plain,
      radius: 18,
      padding: const EdgeInsets.all(14),
      semanticLabel: label,
      // Dokunuş cevaptır: titreşimi sonuç verir.
      tapHaptic: false,
      onTap: interactive ? onTap : null,
      child: LayoutBuilder(builder: (context, c) => _layout(context, c.maxWidth, name, event, t)),
    );
  }

  Widget _layout(BuildContext context, double width, String name, String event, double t) {
    final p = context.palette;
    final scaler = MediaQuery.textScalerOf(context);
    // Yıl zaten iri: büyük yazıda ada yer kalsın diye en çok 1.3 kat büyür.
    final yearScaler = scaler.clamp(maxScaleFactor: 1.3);
    final yearStyle = AppTypography.number(28);
    final plateWidth = _digitsWidth(yearStyle, yearScaler) + 2 * _platePad + 2;
    // Yıl sağa ancak adın sütunu yazı ölçeğiyle ~10 harf alıyorsa sığar; yoksa adın altına iner.
    final wide = width - _iconSize - 24 - plateWidth >= 104 * scaler.scale(17) / 17;
    final head = Row(
      children: [
        IconTile(icon: landmarkIcon(landmark.kind), color: _tileOf(p, landmark.kind), size: _iconSize, radius: 14, iconSize: 22),
        const SizedBox(width: 12),
        // Uzun ad ("Merinos Atatürk Kongre Kültür Merkezi") satıra sarılır; sözcük sığmazsa küçülür, bölünmez.
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              UnbrokenText(name, style: AppTypography.body(17, weight: FontWeight.w800, color: p.ink, height: 1.25)),
              const SizedBox(height: 2),
              UnbrokenText(event, style: AppTypography.body(13, color: p.mut)),
            ],
          ),
        ),
      ],
    );
    final plate = _YearPlate(flip: flip, year: year ?? landmark.year, tone: tone, strength: t, style: yearStyle, scaler: yearScaler);
    if (wide) {
      return Row(children: [Expanded(child: head), const SizedBox(width: 12), SizedBox(width: plateWidth, child: plate)]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [head, const SizedBox(height: 12), plate],
    );
  }

  /// Dört hanenin genişliği (rakamlar eş genişlikte: sayarken kutu oynamaz).
  static double _digitsWidth(TextStyle style, TextScaler scaler) {
    final tp = TextPainter(text: TextSpan(text: '0000', style: style), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)
      ..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }
}

/// Yıl kutusu. [flip] yarıya kadar "?" yüzü, yarıdan sonra yıl yüzü görünür; arada yatay eksende hafif derinlikle
/// döner. Renk gelince kutu açılır, yıl rengi alır ve köşeye ✓ / ✕ rozeti çıkar (renk görmeyen de ayırt etsin).
class _YearPlate extends StatelessWidget {
  const _YearPlate({required this.flip, required this.year, required this.tone, required this.strength, required this.style, required this.scaler});

  final double flip;
  final int year;
  final OlderPhase tone;
  final double strength;
  final TextStyle style;
  final TextScaler scaler;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final back = flip >= .5;
    final (_, strong) = _toneColors(p, tone);
    final ink = switch (tone) {
      OlderPhase.correct => p.successText,
      OlderPhase.wrong => p.errorText,
      OlderPhase.asking => p.ink,
    };
    final face = Container(
      constraints: const BoxConstraints(minHeight: 52),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: _LandmarkCard._platePad, vertical: 6),
      decoration: BoxDecoration(color: Color.lerp(p.sf2, p.sf, strength), borderRadius: BorderRadius.circular(14)),
      child: Text(
        back ? '$year' : '?',
        maxLines: 1,
        softWrap: false,
        textScaler: scaler,
        style: style.copyWith(color: back ? Color.lerp(p.ink, ink, strength) : p.mut),
      ),
    );
    final angle = (back ? flip - 1 : flip) * math.pi;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .0015)
            ..rotateX(angle),
          child: face,
        ),
        if (tone != OlderPhase.asking && strength > 0)
          Positioned(
            top: -7,
            right: -7,
            child: Opacity(
              opacity: strength,
              child: GamePopIn(
                from: .5,
                child: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: strong, shape: BoxShape.circle, border: Border.all(color: p.sf, width: 2)),
                  child: AppIcon(tone == OlderPhase.correct ? AppIcons.check : AppIcons.close, size: 12, color: p.sf, strokeWidth: 3),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Sonuç: ortak panel. Seri, en iyi seri ve süre sayarak gelir; önizlemede son sorunun iki kartı yıllarıyla (eskisi
/// yeşil, yanlışta seçilen kırmızı); altında Günün Turu'nun sıradaki oyunu, paylaşım, puan satırı ve geri sayım.
class _Result extends StatelessWidget {
  const _Result({required this.vm, this.game});

  final OlderViewModel vm;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final older = vm.olderCard;
    OlderPhase phaseOf(Landmark x) {
      if (x.id == older.id) return OlderPhase.correct;
      return vm.perfect ? OlderPhase.asking : OlderPhase.wrong;
    }

    return GameResultPanel(
      success: vm.streak >= OlderViewModel.minStreakForReward,
      headline: l.gameOlderOverTitle(vm.streak),
      caption: vm.perfect ? l.gameOlderPerfect : l.gameOlderAnswer(older.name(l.localeName)),
      stats: [
        GameStat(label: l.gameFrameStatStreak, value: '${vm.streak}', countTo: vm.streak),
        GameStat(label: l.gameFrameStatBest, value: '${vm.best}', countTo: vm.best),
        GameStat.time(label: l.gameFrameStatTime, value: vm.elapsed),
      ],
      preview: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, x) in [vm.known, vm.challenger].indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            _LandmarkCard(landmark: x, showYear: true, tone: phaseOf(x), interactive: false),
          ],
        ],
      ),
      next: const TourNextButton(gameId: GameIds.older),
      shareText: l.gameOlderShareText(dayLabelOf(vm.day, l.localeName), vm.streak),
      game: game,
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
