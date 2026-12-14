import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../router/routes.dart';

/// Ucu canlıda olmayan ya da o an kapalı olan ([UnavailableException]) bir sayfa açık durmaz: itilerek açıldıysa
/// sessizce geri döner, derin bağlantıyla açıldıysa [fallback] yoluna gider. "Yakında" ya da hata gösterilmez.
/// Sayfa yeniden kurulsa da yalnız bir kez ayrılır.
class LeaveWhenUnavailable extends StatefulWidget {
  const LeaveWhenUnavailable({super.key, required this.unavailable, required this.child, this.fallback = Routes.home});

  final bool unavailable;
  final Widget child;

  /// Geri gidilecek sayfa yoksa açılacak yol.
  final String fallback;

  @override
  State<LeaveWhenUnavailable> createState() => _LeaveWhenUnavailableState();
}

class _LeaveWhenUnavailableState extends State<LeaveWhenUnavailable> {
  bool _left = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.unavailable) return widget.child;
    if (!_left) {
      _left = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final router = GoRouter.of(context);
        if (router.canPop()) {
          router.pop();
        } else {
          router.go(widget.fallback);
        }
      });
    }
    return const SizedBox.shrink();
  }
}
