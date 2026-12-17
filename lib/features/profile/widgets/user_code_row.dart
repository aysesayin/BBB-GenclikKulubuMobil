import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'profile_ui.dart';

/// Bursa Hesabı kullanıcı kodu (ortak karar 0056): "Kullanıcı kodun ABCD-EFGH" + kopyala. [code] gösterim biçimindedir
/// (`UserProfile.displayUserCode`) ve o biçimle kopyalanır. Yalnız sahibine, profil başlığında; kodu olmayan üyede
/// çizilmez. Kod paylaşım bağlantısına konmaz.
class UserCodeRow extends StatelessWidget {
  const UserCodeRow({super.key, required this.code});

  final String code;

  Future<void> _copy(BuildContext context) async {
    final copied = context.l10n.commonCopied;
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } on Object {
      return; // Pano erişilemezse sessizce geç: kod ekranda seçilebilir metin.
    }
    Haptics.selection();
    if (context.mounted) showProfileSnack(context, copied);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Büyük yazıda etiket ve kod alt alta iner, satır taşmaz (WCAG 1.4.4 / 1.4.10).
        Flexible(
          child: Semantics(
            label: l.childAprUserCodeSemantics(code),
            excludeSemantics: true,
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l.childAprUserCodeLabel, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut)),
                SelectableText(
                  code,
                  style: AppTypography.number(15, color: p.ink).copyWith(letterSpacing: 1),
                ),
              ],
            ),
          ),
        ),
        // Klavyeyle de odaklanan, adı ve dokunma eylemi aynı düğümde olan düğme (WCAG 2.1.1 / 4.1.2).
        AppIconButton(
          icon: AppIcons.copy,
          semanticLabel: l.childAprUserCodeCopy,
          color: p.teal,
          iconSize: 18,
          onPressed: () => _copy(context),
        ),
      ],
    );
  }
}
