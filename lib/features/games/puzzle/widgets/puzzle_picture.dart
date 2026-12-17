import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/puzzle_scenes.dart';
import '../view_model/puzzle_view_model.dart';
import 'puzzle_motion.dart';

/// Günün resmi: fotoğraf (önbellekli) ya da çizim. [side] kenar uzunluğu; [cacheSide] bellekteki çözünürlük (boyu
/// canlandırılan resimde sabit kalsın, yoksa her karede yeniden yüklenir). Fotoğraf sonradan yüklenemezse düz zemin
/// (başka resim gösterilmez: parçalar ve yerin adı fotoğrafa ait).
class PuzzlePicture extends StatelessWidget {
  const PuzzlePicture({super.key, required this.photo, required this.scene, required this.side, this.cacheSide});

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
class PuzzlePhotoGate extends StatefulWidget {
  const PuzzlePhotoGate({super.key, required this.photo, required this.child});

  final PuzzlePhoto? photo;
  final Widget child;

  @override
  State<PuzzlePhotoGate> createState() => _PhotoGateState();
}

class _PhotoGateState extends State<PuzzlePhotoGate> {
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
  Widget build(BuildContext context) => _ready
      ? widget.child
      : const Shimmer(
          child: SkeletonBox(height: double.infinity, radius: PuzzleMotion.boardRadius),
        );
}

/// Başlanmış oyunun fotoğrafı yüklenemedi: kısa açıklama ve "Tekrar dene".
class PuzzlePhotoError extends StatelessWidget {
  const PuzzlePhotoError({super.key, required this.vm});

  final PuzzleViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return GameSurface(
      tone: GameSurfaceTone.muted,
      radius: PuzzleMotion.boardRadius,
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
