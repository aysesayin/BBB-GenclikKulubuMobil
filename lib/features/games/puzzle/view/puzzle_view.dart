import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameRewardX, GameTextX;
import '../../widgets/tour_next_button.dart';
import '../data/puzzle_scenes.dart';
import '../view_model/puzzle_view_model.dart';

/// Bursa Yapbozu — oyun çerçevesinde ([GameScaffold]). Üstte bilgi satırı ve örnek resim, ortada kare yapboz, altta
/// "Göz at"; çözülünce aralıklar kapanır, resim bir an bütün görünür, sonra [GameResultPanel]: hamle ve süre, resim,
/// yerin adı, Günün Turu'nda sıradaki oyun, paylaşım, puan satırı ve yeni bulmacaya kalan süre. İlk açılışta
/// "Nasıl oynanır?" ([GameIntro]).
class PuzzleView extends StatelessWidget {
  const PuzzleView({super.key, this.game, this.repository, this.store});

  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  /// "Göz at" basılıyken tahtanın üstünde beliren tam resim (testler saydamlığına bakar).
  @visibleForTesting
  static const peekKey = ValueKey('puzzle-peek');

  @override
  Widget build(BuildContext context) {
    final s = store ?? sl<CacheStore>();
    return ChangeNotifierProvider(
      create: (c) => PuzzleViewModel(
        repository ?? sl<GamesRepository>(),
        s,
        size: Provider.of<UiPrefsController?>(c, listen: false)?.easyMode ?? false ? PuzzleViewModel.easySize : PuzzleViewModel.normalSize,
      )..loadPhoto(),
      child: _Body(game: game, store: s),
    );
  }
}

/// Hareket süreleri ve tahta ölçüleri.
abstract final class _Motion {
  /// İki parçanın kayarak yer değiştirmesi.
  static const slide = Duration(milliseconds: 220);

  /// Seçilen / sürüklenen parçanın kalkması, hedefin çökmesi.
  static const lift = Duration(milliseconds: 160);

  /// "Göz at" resminin belirip kaybolması.
  static const peek = Duration(milliseconds: 160);

  /// Doğru yere oturma: önce kayma süresi beklenir, sonra kısa parıltı; en sonda "yerinde" noktası belirir.
  static const settle = Duration(milliseconds: 560);
  static const settleGlowFrom = .39; // ≈ 220 ms

  /// Çözüm: son kayma ve parıltı, aralıkların kapanması (≈ 480–780 ms), ardından bütün resim; toplam 1,5 sn.
  static const reveal = Duration(milliseconds: 1500);
  static const revealClose = Interval(.32, .52, curve: Curves.easeInOutCubic);

  /// Aralıklar kapanınca bütün resim üste biner: kesirli piksel sınırlarındaki kılcal çizgiler de kaybolur.
  static const revealWhole = Interval(.5, .58);

  /// Parçalar arası ve kenardaki ince aralık; tahta ve parça köşeleri.
  static const gap = 3.0;
  static const boardRadius = 16.0;
  static const pieceRadius = 6.0;
}

/// Göz (Göz at) ve iki ok (yer değiştirme) çizgi ikonları, 24×24.
const _eyeIcon = 'M2 12C4.5 7.5 8 5 12 5s7.5 2.5 10 7c-2.5 4.5-6 7-10 7S4.5 16.5 2 12zM12 9a3 3 0 1 0 0 6a3 3 0 1 0 0-6z';
const _swapIcon = 'M7 4 3 8l4 4M3 8h14M17 12l4 4-4 4M21 16H7';

class _Body extends StatefulWidget {
  const _Body({this.game, required this.store});

  final Game? game;
  final CacheStore store;

  @override
  State<_Body> createState() => _BodyState();
}

/// Gün denetimi (gece yarısı ya da uygulamaya dönünce yeni gün), ilk açılış tanıtımı ve "Göz at" durumu. Bu oturumda
/// çözülen günde sonuç, tahtadaki bütün resim gösterildikten sonra gelir ("Hareketi azalt"ta hemen).
class _BodyState extends State<_Body> {
  AppLifecycleListener? _lifecycle;

  /// Çözüm gösterisi biten gün.
  String? _revealedDay;

  /// Kazanma titreşimi verilen gün (bitiş anında bir kez; biten güne yeniden girişte verilmez).
  String? _wonDay;
  late final PuzzleViewModel _vm = context.read<PuzzleViewModel>();
  bool _peek = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => mounted ? _vm.checkDay() : null);
    _vm.addListener(_onVm);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l = context.l10n;
      unawaited(GameIntro.maybeShowOnce(context, gameId: GameIds.puzzle, title: _title(l), steps: _steps(l), store: widget.store));
    });
  }

  @override
  void dispose() {
    _vm.removeListener(_onVm);
    _lifecycle?.dispose();
    super.dispose();
  }

  void _onVm() {
    if (!_vm.finishedNow || _wonDay == _vm.day) return;
    _wonDay = _vm.day;
    GameFeedback.win();
  }

  String _title(AppLocalizations l) => widget.game?.localTitle(l) ?? l.gameNamePuzzle;

  List<GameIntroStep> _steps(AppLocalizations l) => [
    GameIntroStep(icon: GameIcons.puzzle, text: l.gamePuzzleIntro1),
    GameIntroStep(icon: _swapIcon, text: l.gamePuzzleIntro2),
    GameIntroStep(icon: AppIcons.check, text: l.gamePuzzleIntro3),
    GameIntroStep(icon: _eyeIcon, text: l.gamePuzzleIntro4),
  ];

  void _setPeek(bool on) {
    if (_peek != on && mounted) setState(() => _peek = on);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<PuzzleViewModel>();
    final reduce = MediaQuery.disableAnimationsOf(context);
    final title = _title(l);
    final showResult = vm.finished && (!vm.finishedNow || reduce || _revealedDay == vm.day);
    final canPeek = !vm.loadingPhoto && !vm.photoError && !vm.solved;
    return GameScaffold(
      title: title,
      subtitle: dayLabelOf(vm.day, l.localeName),
      onHelp: () => GameIntro.show(context, title: title, steps: _steps(l)),
      overlay: IgnorePointer(child: CelebrationOverlay(play: vm.finishedNow && showResult, haptic: false)),
      scrollable: showResult,
      padding: showResult ? null : const EdgeInsets.fromLTRB(AppSpacing.screenH, 4, AppSpacing.screenH, 16),
      // Çözüm gösterisinde kaybolur ama yerini korur: tahta büyüyüp kaymasın.
      bottomBar: showResult
          ? null
          : AnimatedOpacity(
              opacity: vm.solved ? 0 : 1,
              duration: reduce ? Duration.zero : _Motion.peek,
              child: IgnorePointer(
                ignoring: vm.solved,
                child: _PeekButton(enabled: canPeek, active: _peek && canPeek, onChanged: _setPeek),
              ),
            ),
      body: showResult
          ? _result(context, vm)
          : _Playing(
              key: const ValueKey('play'),
              vm: vm,
              reward: widget.game?.earnableReward ?? 0,
              peek: _peek && canPeek,
              onRevealed: () {
                if (mounted) setState(() => _revealedDay = vm.day);
              },
            ),
    );
  }

  Widget _result(BuildContext context, PuzzleViewModel vm) {
    final l = context.l10n;
    final place = vm.photo?.title ?? switch (vm.scene) {
      PuzzleScene.mountain => l.gamePuzzleSceneMountain,
      PuzzleScene.city => l.gamePuzzleSceneCity,
    };
    final time = Duration(milliseconds: vm.durationMs);
    return GameResultPanel(
      key: const ValueKey('result'),
      success: true,
      headline: l.gameFrameWon,
      caption: l.gamePuzzlePlace(place),
      stats: [
        GameStat(label: l.gameFrameStatMoves, value: Fmt.number(vm.moves), countTo: vm.moves),
        GameStat.time(label: l.gameFrameStatTime, value: time),
      ],
      preview: LayoutBuilder(
        builder: (context, c) {
          final side = math.min(c.maxWidth, 240.0);
          return Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(_Motion.boardRadius),
              child: SizedBox.square(
                dimension: side,
                child: Semantics(image: true, label: place, child: _Picture(photo: vm.photo, scene: vm.scene, side: side)),
              ),
            ),
          );
        },
      ),
      next: const TourNextButton(gameId: GameIds.puzzle),
      shareText: l.gamePuzzleShareText(dayLabelOf(vm.day, l.localeName), vm.moves, Fmt.mmss(time)),
      game: widget.game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
      nextAt: vm.nextPuzzleAt,
      now: vm.now,
      onNextDay: vm.checkDay,
    );
  }
}

/// Günün resmi: fotoğraf (önbellekli) ya da çizim. [side] kenar uzunluğu; [cacheSide] bellekteki çözünürlük (boyu
/// canlandırılan resimde sabit kalsın, yoksa her karede yeniden yüklenir). Fotoğraf sonradan yüklenemezse düz zemin
/// (başka resim gösterilmez: parçalar ve yerin adı fotoğrafa ait).
class _Picture extends StatelessWidget {
  const _Picture({required this.photo, required this.scene, required this.side, this.cacheSide});

  final PuzzlePhoto? photo;
  final PuzzleScene scene;
  final double side;
  final double? cacheSide;

  @override
  Widget build(BuildContext context) {
    final ph = photo;
    if (ph == null) return SvgArt(scene.svg, width: side, height: side, fit: BoxFit.cover);
    return CachedNetworkImage(
      imageUrl: ph.imageUrl,
      width: side,
      height: side,
      fit: BoxFit.cover,
      memCacheWidth: imageCacheWidth(context, width: cacheSide ?? side),
      fadeInDuration: Duration.zero,
      placeholder: (_, _) => ColoredBox(color: context.palette.sf2),
      errorWidget: (_, _, _) => ColoredBox(color: context.palette.sf2),
    );
  }
}

/// Fotoğraf önce belleğe alınır; yüklenemezse VM sıradakine (ya da çizime) geçer, oyun başladıysa "Tekrar dene"
/// açar. O zamana dek iskelet. Fotoğraf ya da deneme değişince anahtarla yeniden kurulur.
class _PhotoGate extends StatefulWidget {
  const _PhotoGate({super.key, required this.photo, required this.child});

  final PuzzlePhoto? photo;
  final Widget child;

  @override
  State<_PhotoGate> createState() => _PhotoGateState();
}

class _PhotoGateState extends State<_PhotoGate> {
  bool _ready = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ph = widget.photo;
    if (ph == null) {
      _ready = true;
      return;
    }
    // Bağımlılık değişse de (ör. MediaQuery) tek yükleme: iki hata bir aday atlatmasın.
    if (_started) return;
    _started = true;
    var failed = false;
    unawaited(
      precacheImage(
        CachedNetworkImageProvider(ph.imageUrl, maxWidth: imageCacheWidth(context, width: 600)),
        context,
        onError: (_, _) => failed = true,
      ).then((_) {
        if (!mounted) return;
        if (failed) {
          context.read<PuzzleViewModel>().photoFailed(ph);
        } else {
          setState(() => _ready = true);
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) =>
      _ready ? widget.child : const Shimmer(child: SkeletonBox(height: double.infinity, radius: _Motion.boardRadius));
}

/// Başlanmış oyunun fotoğrafı yüklenemedi: kısa açıklama ve "Tekrar dene".
class _PhotoError extends StatelessWidget {
  const _PhotoError({required this.vm});

  final PuzzleViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return GameSurface(
      tone: GameSurfaceTone.muted,
      radius: _Motion.boardRadius,
      padding: const EdgeInsets.all(20),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(AppIcons.wifiOff, size: 32, color: p.mut),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  l.gamePuzzlePhotoFailed,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink, height: 1.35),
                ),
              ),
              const SizedBox(height: 14),
              AppButton(label: l.commonRetry, size: AppButtonSize.medium, onPressed: vm.retryPhoto),
            ],
          ),
        ),
      ),
    );
  }
}

/// Oyun gövdesi: bilgi satırı (yerindeki parça, hamle, puan, örnek resim) ve sığan en büyük kare tahta. Tahta
/// [minBoard]'dan küçük kalacaksa (kısa ekran, büyük yazı) tahta o boyda kalır, gövde kayar. Çözülünce tahta bütün
/// resmi gösterir, sonra [onRevealed].
class _Playing extends StatelessWidget {
  const _Playing({super.key, required this.vm, required this.reward, required this.peek, required this.onRevealed});

  final PuzzleViewModel vm;
  final int reward;
  final bool peek;
  final VoidCallback onRevealed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final info = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  l.gamePuzzleInPlace(vm.placedCount, vm.pieceCount),
                  style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                ),
              ),
              const SizedBox(height: 2),
              Text(l.gameMemoryMoves(vm.moves), style: AppTypography.number(14, color: p.mut)),
              if (reward > 0) ...[
                const SizedBox(height: 2),
                Text(
                  l.gameRewardUpTo(Fmt.number(reward)),
                  style: AppTypography.body(13, weight: FontWeight.w800, color: p.accentText),
                ),
              ],
            ],
          ),
        ),
        if (!vm.loadingPhoto) ...[
          const SizedBox(width: 12),
          Semantics(
            image: true,
            label: l.gamePuzzleReference,
            child: SizedBox.square(
              dimension: 64,
              child: GameSurface(
                radius: 12,
                clipBehavior: Clip.antiAlias,
                child: _Picture(photo: vm.photo, scene: vm.scene, side: 64),
              ),
            ),
          ),
        ],
      ],
    );
    // Sığan en büyük kare (genişliği çerçeve sınırlar).
    final board = Align(
      alignment: Alignment.topCenter,
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, c) => vm.loadingPhoto
              ? const Shimmer(child: SkeletonBox(height: double.infinity, radius: _Motion.boardRadius))
              : vm.photoError
              ? _PhotoError(vm: vm)
              : _PhotoGate(
                  key: ValueKey((vm.day, vm.photo?.imageUrl ?? vm.scene.name, vm.photoAttempt)),
                  photo: vm.photo,
                  child: _Board(vm: vm, side: c.maxWidth, peek: peek, onRevealed: onRevealed),
                ),
        ),
      ),
    );
    // Sığarsa gövde tam dolar, kaydırma olmaz (kaydırılacak yer yokken kaydırma hareketi de dinlenmez); sığmazsa tahta
    // [minBoard] boyda kalır, gövde kayar. Parça sürükleme kaydırmaya üstün gelir (tahta, kaydırmadan önce yakalar).
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                const SizedBox(height: 16),
                Expanded(child: _IntrinsicHeightOf(height: math.min(box.maxWidth, minBoard), child: board)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Tahtanın en küçük kenarı (dar ekranda genişlik).
  static const minBoard = 260.0;
}

/// İçsel yüksekliği [height] olan sarmalayıcı (içindeki LayoutBuilder içsel ölçü veremez): [IntrinsicHeight] içinde
/// tahta en az bu boyda sayılır.
class _IntrinsicHeightOf extends SingleChildRenderObjectWidget {
  const _IntrinsicHeightOf({required this.height, super.child});

  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderIntrinsicHeightOf(height);

  @override
  void updateRenderObject(BuildContext context, _RenderIntrinsicHeightOf renderObject) => renderObject.height = height;
}

class _RenderIntrinsicHeightOf extends RenderProxyBox {
  _RenderIntrinsicHeightOf(this._height);

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicHeight(double width) => _height;

  @override
  double computeMaxIntrinsicHeight(double width) => _height;

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;
}

/// "Göz at": basılı tuttukça tahtanın üstünde resmin tamamı belirir; bırakınca kaybolur. Hamle sayılmaz. Ekran
/// okuyucuda dokunuş aç/kapa yapar (basılı tutmak orada zor).
class _PeekButton extends StatelessWidget {
  const _PeekButton({required this.enabled, required this.active, required this.onChanged});

  final bool enabled, active;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final fg = active ? p.onCta : p.ink;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      toggled: active,
      label: l.gamePuzzlePeek,
      hint: l.gamePuzzlePeekHint,
      onTap: enabled ? () => onChanged(!active) : null,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: enabled
            ? (_) {
                GameFeedback.tap();
                onChanged(true);
              }
            : null,
        onPointerUp: (_) => onChanged(false),
        onPointerCancel: (_) => onChanged(false),
        child: AnimatedOpacity(
          opacity: enabled ? 1 : .45,
          duration: reduce ? Duration.zero : _Motion.peek,
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : _Motion.peek,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: active ? p.cta : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: active ? p.cta : p.line, width: 2),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(_eyeIcon, size: 20, color: fg, strokeWidth: 2.4),
                const SizedBox(width: 8),
                Flexible(child: Text(l.gamePuzzlePeek, style: AppTypography.buttonM.copyWith(color: fg))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// n×n tahta: tepside ince aralıklı, yuvarlak köşeli parçalar ([GameSurface]). Her parça resmin tamamını kendi
/// dilimiyle kırpar. Yer değiştiren iki parça kayarak birbirinin yerine geçer; sürüklenen parça parmağı izler,
/// bırakılacağı yer çöker ve seçili tonuna geçer. Çözülünce aralıklar ve köşeler kapanır, resim tek parça görünür;
/// gösteri bitince [onRevealed]. "Hareketi azalt"ta her şey hemen son hâlinde.
class _Board extends StatefulWidget {
  const _Board({required this.vm, required this.side, required this.peek, required this.onRevealed});

  final PuzzleViewModel vm;
  final double side;
  final bool peek;
  final VoidCallback onRevealed;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(vsync: this, duration: _Motion.reveal)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onRevealed();
    });
  late final Animation<double> _closed = CurvedAnimation(parent: _reveal, curve: _Motion.revealClose);

  /// Son görülen dizilim: değişince kımıldayan parçalar öne alınır (kayarken komşunun altında kalmasın).
  late List<int> _last = widget.vm.order;
  Set<int> _raised = const {};

  /// Sürükleme: başladığı konum, parmağın yolu, bırakılacak konum.
  int? _from;
  Offset _delta = Offset.zero;
  int? _over;

  PuzzleViewModel get _vm => widget.vm;
  int get _n => _vm.size;

  @override
  void initState() {
    super.initState();
    // Çözülmüş tahta yeniden kurulduysa aralıklar zaten kapalı.
    if (_vm.solved) _reveal.forward(from: _Motion.revealClose.end);
  }

  @override
  void didUpdateWidget(_Board old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  /// Dizilim değiştiyse (yer değiştirme): kımıldayanları öne al, titreşimi ver (yerine oturan → doğru, yoksa seçim;
  /// çözümün kazanma titreşimi sayfada); çözüldüyse gösteriyi başlat.
  void _sync() {
    final now = _vm.order;
    final before = _last;
    if (!listEquals(now, before)) {
      _raised = {for (var i = 0; i < now.length && i < before.length; i++) if (now[i] != before[i]) now[i]};
      _last = now;
      if (now.length == before.length) {
        final settled = [for (var i = 0; i < now.length; i++) if (now[i] == i && before[i] != i) i].isNotEmpty;
        // Çözümün kazanma titreşimi sayfada (_BodyState._onVm).
        if (!_vm.solved) {
          if (settled) {
            GameFeedback.correct();
          } else {
            GameFeedback.select();
          }
        }
      }
    }
    if (_vm.solved && _reveal.isDismissed) _reveal.forward();
  }

  /// [local] noktasının üstündeki konum; tahta dışı → null.
  int? _slotAt(Offset local) {
    final side = widget.side;
    if (local.dx < 0 || local.dy < 0 || local.dx >= side || local.dy >= side) return null;
    final cell = side / _n;
    return (local.dy ~/ cell).clamp(0, _n - 1) * _n + (local.dx ~/ cell).clamp(0, _n - 1);
  }

  bool _movable(int? at) => at != null && !_vm.finished && !_vm.isPlaced(at);

  void _tapUp(TapUpDetails d) {
    final at = _slotAt(d.localPosition);
    if (!_movable(at)) return;
    // Seçme / bırakma burada titrer; yer değiştirmenin titreşimi [_sync]'te (yerine oturduysa "doğru").
    final s = _vm.selected;
    if (s == null || s == at) GameFeedback.select();
    _vm.tap(at!);
  }

  void _panStart(DragStartDetails d) {
    final at = _slotAt(d.localPosition);
    if (!_movable(at)) return;
    GameFeedback.select();
    setState(() {
      _from = at;
      _delta = Offset.zero;
      _over = null;
      _raised = {_vm.pieceAt(at!)};
    });
  }

  void _panUpdate(DragUpdateDetails d) {
    final from = _from;
    if (from == null) return;
    final cell = widget.side / _n;
    _delta += d.delta;
    // Hedef, parçanın ortasının altındaki konum.
    final at = _slotAt(Offset((from % _n + .5) * cell, (from ~/ _n + .5) * cell) + _delta);
    setState(() => _over = at == from || !_movable(at) ? null : at);
  }

  void _panEnd() {
    final from = _from;
    if (from == null) return;
    final to = _over;
    if (to != null && !_vm.finished) unawaited(_vm.swap(from, to));
    setState(() {
      _from = null;
      _over = null;
      _delta = Offset.zero;
      _sync();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final vm = _vm;
    final n = _n;
    // Öndekiler en sonda: kımıldayan, seçili, en üstte sürüklenen.
    final from = _from;
    final back = <int>[], front = <int>[];
    for (var pos = 0; pos < vm.pieceCount; pos++) {
      if (pos == from) continue;
      (pos == vm.selected || _raised.contains(vm.pieceAt(pos)) ? front : back).add(pos);
    }
    final layers = [...back, ...front, ?from];
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      gestures: {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (r) => r.onTapUp = _tapUp,
        ),
        _PieceDrag: GestureRecognizerFactoryWithHandlers<_PieceDrag>(
          () => _PieceDrag(canStart: (at) => _movable(_slotAt(at))),
          (r) => r
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = _panStart
            ..onUpdate = _panUpdate
            ..onEnd = ((_) => _panEnd())
            ..onCancel = _panEnd,
        ),
      },
      child: AnimatedBuilder(
        animation: _reveal,
        builder: (context, _) {
          final closed = _closed.value;
          final whole = _Motion.revealWhole.transform(_reveal.value);
          final gap = _Motion.gap * (1 - closed);
          final tile = (widget.side - (n + 1) * gap) / n;
          final step = tile + gap;
          final picture = _Picture(photo: vm.photo, scene: vm.scene, side: n * tile, cacheSide: widget.side);
          return ClipRRect(
            borderRadius: BorderRadius.circular(_Motion.boardRadius),
            child: ColoredBox(
              color: p.sf2,
              child: Stack(
                children: [
                  for (final pos in layers)
                    _pieceAt(
                      pos,
                      l: l,
                      reduce: reduce,
                      gap: gap,
                      tile: tile,
                      step: step,
                      closed: closed,
                      picture: picture,
                    ),
                  if (whole > 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: whole,
                          child: _Picture(photo: vm.photo, scene: vm.scene, side: widget.side),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        key: PuzzleView.peekKey,
                        opacity: widget.peek ? .92 : 0,
                        duration: reduce ? Duration.zero : _Motion.peek,
                        child: _Picture(photo: vm.photo, scene: vm.scene, side: widget.side),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// [pos] konumundaki parça. Konum "parça birimiyle" canlandırılır (aralık kapanırken de doğru yerde kalsın).
  Widget _pieceAt(
    int pos, {
    required AppLocalizations l,
    required bool reduce,
    required double gap,
    required double tile,
    required double step,
    required double closed,
    required Widget picture,
  }) {
    final vm = _vm;
    final n = _n;
    final piece = vm.pieceAt(pos);
    final placed = vm.isPlaced(pos);
    final selected = vm.selected == pos;
    final dragging = pos == _from;
    final target = Offset((pos % n).toDouble(), (pos ~/ n).toDouble()) + (dragging ? _delta / step : Offset.zero);
    final label = placed
        ? l.gamePuzzlePieceDone(pos + 1)
        : selected
        ? l.gamePuzzlePieceSelected(pos + 1)
        : l.gamePuzzlePiece(pos + 1);
    return TweenAnimationBuilder<Offset>(
      key: ValueKey(piece),
      tween: Tween(end: target),
      duration: dragging || reduce ? Duration.zero : _Motion.slide,
      curve: Curves.easeOutCubic,
      builder: (context, u, child) =>
          Positioned(left: gap + u.dx * step, top: gap + u.dy * step, width: tile, height: tile, child: child!),
      child: Semantics(
        container: true,
        button: !placed,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: placed || vm.finished ? null : () => vm.tap(pos),
        child: _Tile(
          piece: piece,
          n: n,
          tile: tile,
          radius: _Motion.pieceRadius * (1 - closed),
          closed: closed,
          picture: picture,
          placed: placed,
          lifted: dragging || selected,
          sunk: pos == _over,
        ),
      ),
    );
  }
}

/// Parça sürükleme: kaydırma payı dokunma payı kadar (varsayılan kaydırmanın iki katı; parça parmağa geç yetişirdi).
/// Yalnız oynanabilir parçanın üstünde başlar; başka yerde (yerindeki parça, bitmiş oyun) gövdenin kaydırması çalışır.
class _PieceDrag extends PanGestureRecognizer {
  _PieceDrag({required this.canStart});

  /// Dokunulan nokta (tahtaya göre) sürüklenebilir parçanın üstünde mi.
  final bool Function(Offset local) canStart;

  @override
  bool isPointerAllowed(PointerEvent event) => canStart(event.localPosition) && super.isPointerAllowed(event);

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved.abs() > computeHitSlop(pointerDeviceKind, gestureSettings);
}

/// Tek parça: resmin [piece]. dilimi, [GameSurface] içinde. Seçili ya da sürüklenen parça hafifçe kalkar (büyür,
/// yumuşak gölge, seçili tonu), bırakılacak yer çöker (seçili tonu). Doğru yerine gelince kısa bir parıltıyla oturur
/// (doğru tonu), sonra kilitli tonda kalır; köşesinde küçük bir "yerinde" noktası. [closed] çözümde 0→1: çerçeve ve
/// nokta söner.
class _Tile extends StatefulWidget {
  const _Tile({
    required this.piece,
    required this.n,
    required this.tile,
    required this.radius,
    required this.closed,
    required this.picture,
    required this.placed,
    required this.lifted,
    required this.sunk,
  });

  final int piece, n;
  final double tile, radius, closed;
  final Widget picture;
  final bool placed, lifted, sunk;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> with SingleTickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(vsync: this, duration: _Motion.settle, value: 1);

  @override
  void didUpdateWidget(_Tile old) {
    super.didUpdateWidget(old);
    if (widget.placed && !old.placed) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _settle.value = 1;
      } else {
        _settle.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w = widget;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final row = w.piece ~/ w.n;
    final col = w.piece % w.n;
    double at(int i) => w.n == 1 ? 0 : -1 + 2 * i / (w.n - 1);
    final r = BorderRadius.circular(w.radius);
    final slice = OverflowBox(
      minWidth: w.tile * w.n,
      maxWidth: w.tile * w.n,
      minHeight: w.tile * w.n,
      maxHeight: w.tile * w.n,
      alignment: Alignment(at(col), at(row)),
      child: w.picture,
    );
    final shadow = p.isDark ? Colors.black.withValues(alpha: .5) : p.onTile.withValues(alpha: .26);
    final lift = reduce ? Duration.zero : _Motion.lift;
    final dot = (w.tile * .2).clamp(12.0, 18.0);
    return AnimatedBuilder(
      animation: _settle,
      child: slice,
      builder: (context, slice) {
        final t = _settle.value;
        final glowing = w.placed && t > _Motion.settleGlowFrom && t < 1;
        // Parıltı: kayma bitince 0→1→0.
        final glow = glowing ? math.sin((t - _Motion.settleGlowFrom) / (1 - _Motion.settleGlowFrom) * math.pi) : 0.0;
        final mark = w.placed ? const Interval(.7, 1, curve: Curves.easeOut).transform(t) * (1 - w.closed) : 0.0;
        final tone = w.lifted || w.sunk
            ? GameSurfaceTone.selected
            : w.placed
            ? (glowing ? GameSurfaceTone.correct : GameSurfaceTone.locked)
            : GameSurfaceTone.plain;
        // Çözümde çerçeve söner: resim tek parça.
        final border = w.closed > 0 ? GameSurface.colorsOf(p, tone).border.withValues(alpha: 1 - w.closed) : null;
        return Transform.scale(
          scale: 1 + .05 * glow,
          child: AnimatedScale(
            scale: w.lifted ? 1.07 : (w.sunk ? .93 : 1),
            duration: lift,
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: lift,
              decoration: BoxDecoration(
                borderRadius: r,
                boxShadow: [
                  BoxShadow(
                    color: w.lifted ? shadow : shadow.withValues(alpha: 0),
                    blurRadius: 16,
                    offset: Offset(0, w.lifted ? 6 : 0),
                  ),
                ],
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: r,
                  boxShadow: [
                    if (glow > 0)
                      BoxShadow(color: p.success.withValues(alpha: .6 * glow), blurRadius: 14 * glow, spreadRadius: 1.5 * glow),
                  ],
                ),
                child: GameSurface(
                  tone: tone,
                  radius: w.radius,
                  borderColor: border,
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      slice!,
                      if (glow > 0) ColoredBox(color: Colors.white.withValues(alpha: .38 * glow)),
                      if (mark > 0)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Opacity(
                            opacity: mark,
                            child: Container(
                              width: dot,
                              height: dot,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.success,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              child: AppIcon(AppIcons.check, size: dot * .6, color: Colors.white, strokeWidth: 3.2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
