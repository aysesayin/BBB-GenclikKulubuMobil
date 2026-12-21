import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/profile/child_link.dart';
import '../../../../l10n/l10n.dart';

/// Cihaz sınırı dolunca (409 `cocuk.cihaz_siniri`) bağlı cihazların adları; son kullanımı 7 günden eski olan
/// "Uzun süredir kullanılmıyor" diye işaretlenir (sözleşme §6.1: uygulama silinmiş olabilir, önce o kaldırılır).
class ChildDeviceList extends StatelessWidget {
  const ChildDeviceList({super.key, required this.devices, this.now});

  final List<ChildLinkedDevice> devices;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    if (devices.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final at = now ?? DateTime.now().toUtc();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.childLinkDevicesTitle, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut)),
        ),
        const SizedBox(height: 6),
        for (final d in devices)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Text(d.deviceName ?? l.childLinkDeviceUnnamed, style: AppTypography.body(14, weight: FontWeight.w700, color: p.ink)),
                  ),
                  if (d.isStale(at)) Text(l.childLinkDeviceStale, style: AppTypography.body(12, weight: FontWeight.w700, color: p.errorText)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
