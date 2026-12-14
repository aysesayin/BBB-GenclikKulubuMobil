import 'package:flutter/widgets.dart';

import '../../../core/theme/locale_controller.dart';
import '../optional_content.dart';

/// Dil seçicide sunulacak diller: uygulamanın desteklediği diller (`tr`, `en`) ∩ sunucuda etkin olanlar
/// (`GET diller?aktifMi=true`). Türkçe ve şu anki dil her zaman listede; uç okunamazsa bütün desteklenen diller.
class ActiveLanguagesBuilder extends StatefulWidget {
  const ActiveLanguagesBuilder({super.key, required this.current, required this.builder});

  final String current;
  final Widget Function(BuildContext context, List<String> offered) builder;

  /// Uygulama oturumu boyunca bir kez okunur.
  static Future<Set<String>>? _active;

  static List<String> offered(Set<String> active, String current) => [
    for (final c in LocaleController.supported)
      if (c == 'tr' || c == current || active.isEmpty || active.contains(c)) c,
  ];

  /// Testler arası önbelleği sıfırlar.
  static void resetForTest() => _active = null;

  @override
  State<ActiveLanguagesBuilder> createState() => _ActiveLanguagesBuilderState();
}

class _ActiveLanguagesBuilderState extends State<ActiveLanguagesBuilder> {
  Set<String> _active = const {};

  @override
  void initState() {
    super.initState();
    final repo = optionalContentRepository();
    if (repo == null) return;
    ActiveLanguagesBuilder._active ??= repo.activeLanguages().then((r) => r.dataOrNull ?? const <String>{});
    ActiveLanguagesBuilder._active!.then((v) {
      if (mounted && v.isNotEmpty) setState(() => _active = v);
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, ActiveLanguagesBuilder.offered(_active, widget.current));
}
