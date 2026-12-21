import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/interceptors/child_access_interceptor.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../l10n/l10n.dart';
import 'child_parent_note.dart';

/// Çocuk oturumunda kullanıcının başlattığı işlem (GET dışı) 403 `cocuk.veli_gerekli` / `cocuk.izin_kapali` aldıysa
/// (ekranda düğmesi gizlenmemiş bir veli işlemi, ya da veli bölümü az önce kapattı) "Velinin işi" kutusu açılır (site
/// `CocukKisitDiyalogu`). Kabukta tek kopya; [navigatorKey] kutunun açılacağı kök gezgindir.
class ChildRestrictionListener extends StatefulWidget {
  const ChildRestrictionListener({super.key, required this.controller, required this.navigatorKey, required this.child});

  final ChildAccessController controller;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<ChildRestrictionListener> createState() => _ChildRestrictionListenerState();
}

class _ChildRestrictionListenerState extends State<ChildRestrictionListener> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    widget.controller.restriction.addListener(_onRestriction);
  }

  @override
  void didUpdateWidget(ChildRestrictionListener old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.restriction.removeListener(_onRestriction);
      widget.controller.restriction.addListener(_onRestriction);
    }
  }

  @override
  void dispose() {
    widget.controller.restriction.removeListener(_onRestriction);
    super.dispose();
  }

  void _onRestriction() {
    final r = widget.controller.restriction.value;
    final context = widget.navigatorKey.currentContext;
    // Kutu zaten açıksa ikincisi açılmaz (aynı anda gelen 403'ler).
    if (r == null || _open || context == null || !context.mounted) return;
    _open = true;
    unawaited(showChildRestrictionSheet(context, r).whenComplete(() => _open = false));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// "Velinin işi" kutusu: kısıt notu ([ChildParentNote]) + "Tamam".
Future<void> showChildRestrictionSheet(BuildContext context, ChildRestriction r) => AppSheet.show<void>(
  context,
  builder: (ctx) {
    final l = ctx.l10n;
    final permission = r.permissionOff ? ChildPermission.parse(r.permission) : null;
    return Column(
      key: const Key('childRestrictionSheet'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.childRestrictedTitle, style: AppTypography.display(24, height: 1.1, color: ctx.palette.ink)),
        ),
        const SizedBox(height: 14),
        // `izin_kapali` ama bölüm adı gelmediyse genel "kapalı" metni yerine veliye ait iş anlatılmasın: hata metni.
        if (r.permissionOff && permission == null)
          Text(l.errorChildPermissionOff, style: AppTypography.body(15, color: ctx.palette.ink, height: 1.4))
        else
          ChildParentNote(permission: permission),
        const SizedBox(height: 18),
        AppButton(label: l.commonDone, onPressed: () => Navigator.of(ctx).pop()),
      ],
    );
  },
);
