import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/live_contact_flow.dart';

/// Sheet başlığı (tasarımdaki iletişim değiştirme sheet'iyle aynı: display 24).
class ContactSheetTitle extends StatelessWidget {
  const ContactSheetTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: AppTypography.display(24, color: context.palette.ink)),
  );
}

/// Sheet içi açıklama metni.
class ContactSheetNote extends StatelessWidget {
  const ContactSheetNote(this.text, {super.key, this.size = 15});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(text, style: AppTypography.body(size, color: context.palette.mut, height: 1.4));
}

/// Formun yerine geçen içerik: yeniden giriş (tek düğme) ya da "Yakında" (kapat).
class ContactBlockBody extends StatelessWidget {
  const ContactBlockBody({super.key, required this.block, required this.busy, required this.onReconnect, this.error});

  final ContactBlock block;
  final bool busy;
  final VoidCallback onReconnect;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final reconnect = block == ContactBlock.reconnect;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ContactSheetTitle(reconnect ? l.contactChgReconnectTitle : l.contactChgClosedTitle),
        const SizedBox(height: 10),
        ContactSheetNote(reconnect ? l.contactChgReconnectBody : l.contactChgClosedBody),
        if (error case final e?) ...[const SizedBox(height: 12), InlineAlert(e)],
        const SizedBox(height: 18),
        if (reconnect)
          AppButton(label: l.contactChgReconnectCta, busy: busy, onPressed: onReconnect)
        else
          AppButton(label: l.commonClose, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}

/// Ayarlar satırından açılan yeniden giriş sheet'i; true → kişi "Yeniden giriş yap"a bastı.
Future<bool> showContactReconnectSheet(BuildContext context) async {
  final result = await AppSheet.show<bool>(
    context,
    builder: (sheet) => ContactBlockBody(block: ContactBlock.reconnect, busy: false, onReconnect: () => Navigator.of(sheet).pop(true)),
  );
  return result ?? false;
}

/// "Kodu tekrar gönder"; süre dolana kadar pasif ve geri sayım gösterir (saniyede bir yeniden çizilir).
class ContactResendButton extends StatefulWidget {
  const ContactResendButton({super.key, required this.secondsLeft, required this.onPressed, required this.enabled});

  final int Function() secondsLeft;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  State<ContactResendButton> createState() => _ContactResendButtonState();
}

class _ContactResendButtonState extends State<ContactResendButton> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final left = widget.secondsLeft();
    return AppButton.text(
      label: left > 0 ? l.contactChgResendIn(left) : l.profileOtpResend,
      onPressed: widget.enabled && left == 0 ? widget.onPressed : null,
    );
  }
}
