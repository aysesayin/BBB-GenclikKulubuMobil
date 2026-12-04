import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/profile/delete_request.dart';
import '../../../l10n/l10n.dart';
import 'bursa_hesap_link.dart';
import 'confirm_sheet.dart';
import 'profile_ui.dart';

/// KVKK hesap silme talebi: pembe çerçeveli buton + açıklama. Onay sheet'i sonrası [onRequest]
/// çağrılır; başarıda makbuzla [Routes.deleteRequested] ekranına geçilir, hatada snackbar.
class DeleteAccountSection extends StatefulWidget {
  const DeleteAccountSection({super.key, required this.onRequest});

  final Future<ApiResult<DeleteRequestReceipt>> Function() onRequest;

  @override
  State<DeleteAccountSection> createState() => _DeleteAccountSectionState();
}

class _DeleteAccountSectionState extends State<DeleteAccountSection> {
  bool _busy = false;

  Future<void> _start() async {
    final l = context.l10n;
    final ok = await showConfirmSheet(
      context,
      title: l.profileDeleteConfirmTitle,
      message: ApiConfig.isLive ? l.profileDeleteConfirmMessageLive : l.profileDeleteConfirmMessage,
      confirmLabel: l.profileDeleteConfirmCta,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final result = await widget.onRequest();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(:final data):
        context.go(Routes.deleteRequested, extra: data);
      case Failure(:final error):
        showProfileSnack(context, errorMessageOf(context, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          enabled: !_busy,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: _busy ? null : _start,
              borderRadius: BorderRadius.circular(26),
              // En az 52 px; büyük yazıda etiket iki satıra inerse düğme uzar (kırpılmaz).
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: p.pinkT, width: 2),
                ),
                child: _busy
                    ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 3, color: p.pinkT))
                    : Text(
                        l.profileDeleteCta,
                        textAlign: TextAlign.center,
                        style: AppTypography.body(15, weight: FontWeight.w900, color: p.pinkT),
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          ApiConfig.isLive ? l.profileDeleteNoteLive : l.profileDeleteNote,
          textAlign: TextAlign.center,
          style: AppTypography.body(12, color: p.mut),
        ),
      ],
    );
  }
}

/// Canlı: Bursa Hesabı (belediye hizmetlerinde ortak merkezi kimlik) ayrı bir hesaptır; onu silmek isteyen için
/// [DeleteAccountSection]'ın altında sade bir bağlantı (Gençlik Kulübü verisinin silinmesi talep ile yapılır).
class CentralDeleteSection extends StatelessWidget {
  const CentralDeleteSection({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () => openBursaHesap(context),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Text(
            l.profileDeleteCentralNote,
            textAlign: TextAlign.center,
            style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut).copyWith(decoration: TextDecoration.underline),
          ),
        ),
      ),
    );
  }
}
