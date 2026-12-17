import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../view_model/puzzle_view_model.dart';
import 'puzzle_board.dart';
import 'puzzle_hud.dart';
import 'puzzle_motion.dart';
import 'puzzle_picture.dart';

/// Oyun gövdesi: üst şerit ([PuzzleHud]: yerindeki parça, hamle, süre, puan) ve sığan en büyük kare tahta; tahta
/// yumuşak gölgeli bir tepsinin içinde. Tahta [minBoard]'dan küçük kalacaksa (kısa ekran, büyük yazı) tahta o boyda
/// kalır, gövde kayar. Çözülünce tahta bütün resmi gösterir, sonra [onRevealed].
class PuzzlePlaying extends StatelessWidget {
  const PuzzlePlaying({
    super.key,
    required this.vm,
    required this.reward,
    this.inTour = false,
    required this.peek,
    required this.onRevealed,
  });

  final PuzzleViewModel vm;
  final int reward;

  /// Oyun bugünün Günün Turu'nda: şeritte süre şartı.
  final bool inTour;
  final bool peek;
  final VoidCallback onRevealed;

  /// Tahtanın (tepsi dahil) en küçük kenarı (dar ekranda genişlik).
  static const minBoard = 260.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const tray = PuzzleMotion.trayPadding;
    // Sığan en büyük kare (genişliği çerçeve sınırlar). Tepsi: yüzey rengi, ince çizgi, yumuşak gölge; içinde tahta.
    final board = Align(
      alignment: Alignment.topCenter,
      child: AspectRatio(
        aspectRatio: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.sf,
            borderRadius: BorderRadius.circular(PuzzleMotion.boardRadius + tray),
            border: Border.all(color: vm.solved ? p.success : p.line, width: vm.solved ? 2 : 1),
            boxShadow: p.cardShadow,
          ),
          child: Padding(
            padding: const EdgeInsets.all(tray),
            child: LayoutBuilder(
              builder: (context, c) => vm.loadingPhoto
                  ? const Shimmer(
                      child: SkeletonBox(height: double.infinity, radius: PuzzleMotion.boardRadius),
                    )
                  : vm.photoError
                  ? PuzzlePhotoError(vm: vm)
                  : PuzzlePhotoGate(
                      key: ValueKey((vm.day, vm.photo?.imageUrl ?? vm.scene.name, vm.photoAttempt)),
                      photo: vm.photo,
                      child: PuzzleBoard(vm: vm, side: c.maxWidth, peek: peek, onRevealed: onRevealed),
                    ),
            ),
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
                PuzzleHud(vm: vm, reward: reward, inTour: inTour),
                const SizedBox(height: 16),
                Expanded(
                  child: _IntrinsicHeightOf(height: math.min(box.maxWidth, minBoard), child: board),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
