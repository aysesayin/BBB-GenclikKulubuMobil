import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../widgets/services_icons.dart';

/// Başvuru formunda doldurulacak yerlerin kaydırma anahtarları (kimlikler `ApplyTargetId`): "Göster" ve kapalı
/// düğme ilk eksiğe kaydırır.
class ApplyTargets {
  final _keys = <String, GlobalKey>{};

  GlobalKey keyOf(String id) => _keys.putIfAbsent(id, () => GlobalKey(debugLabel: 'apply-$id'));

  /// [id]'li yeri ekranın üst kısmına getirir; çizili değilse bir şey yapmaz. [alignment]: üstten uzaklık (0–1); içeriğin
  /// üstünde duran başlığı olan sayfada büyütülür.
  Future<void> reveal(String id, {double alignment = .1}) async {
    final ctx = _keys[id]?.currentContext;
    if (ctx == null || !ctx.mounted) return;
    await Scrollable.ensureVisible(
      ctx,
      alignment: alignment,
      duration: ctx.reduceMotion ? Duration.zero : AppDurations.sheet,
      curve: Curves.easeOutCubic,
    );
  }
}

/// Formdaki bir yeri [ApplyTargets]'a kaydeder (üstte yoksa olduğu gibi çizer). Eksik olsun olmasın hep sarılır:
/// sarmalayıcı eklenip kalksaydı içteki metin alanının durumu sıfırlanırdı.
class ApplyTarget extends StatelessWidget {
  const ApplyTarget({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final targets = Provider.of<ApplyTargets?>(context, listen: false);
    return targets == null ? child : KeyedSubtree(key: targets.keyOf(id), child: child);
  }
}

/// Eksik yerin notu: ikon + kısa metin. [error] kırmızı (kişi "Göster"e dokundu), değilse sarı yönlendirme.
class ApplyMissingNote extends StatelessWidget {
  const ApplyMissingNote(this.text, {super.key, this.error = true, this.padding = const EdgeInsets.only(top: 6)});

  final String text;
  final bool error;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = error ? p.errorText : p.warningText;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AppIcon(SvcIcons.alert, size: 15, color: color, strokeWidth: 2.6),
          ),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: AppTypography.body(12, weight: FontWeight.w800, color: color, height: 1.35))),
        ],
      ),
    );
  }
}

/// Onay satırı çerçevesi: [error] iken kırmızı kenar, açık kırmızı zemin ve altında [message]; değilse kenar görünmez.
/// Kenar ve iç boşluk hep aynı: kırmızıya dönünce satır kaymaz.
class ApplyAttentionFrame extends StatelessWidget {
  const ApplyAttentionFrame({super.key, required this.error, required this.message, required this.child});

  final bool error;
  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppDurations.chip,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: error ? p.errorSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: error ? p.error : Colors.transparent, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          if (error) ApplyMissingNote(message, padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 8, 10)),
        ],
      ),
    );
  }
}
