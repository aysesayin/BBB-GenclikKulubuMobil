import 'package:flutter/material.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/api_result.dart';
import '../../../core/utils/html_text.dart';
import '../../../data/repositories/app_repository.dart';
import '../../profile/widgets/legal_links.dart';

/// Yayındaki "İptal ve iade koşulları" metnini aynı ekranın üstünde açan bağlantı; metin yayında değilse ya da
/// alınamazsa çizilmez.
class RefundPolicyLink extends StatefulWidget {
  const RefundPolicyLink({super.key, required this.label, required this.title});

  /// [title]: açılan sayfanın başlığı ve bağlantının erişilebilir adı.
  final String label, title;

  /// Uygulama yasal metin anahtarı (`LiveAppService.refundPolicyKey`).
  static const legalKey = 'refund-policy';

  @override
  State<RefundPolicyLink> createState() => _RefundPolicyLinkState();
}

class _RefundPolicyLinkState extends State<RefundPolicyLink> {
  String? _text;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!sl.isRegistered<AppRepository>()) return;
    final text = (await sl<AppRepository>().legalText(RefundPolicyLink.legalKey)).dataOrNull;
    if (mounted && text != null && HtmlText.hasContent(text)) setState(() => _text = text);
  }

  @override
  Widget build(BuildContext context) => switch (_text) {
    null => const SizedBox.shrink(),
    final text => Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        onPressed: () => showLegalText(context, title: widget.title, text: Future.value(Success(text))),
        child: Text(widget.label, semanticsLabel: widget.title),
      ),
    ),
  };
}
