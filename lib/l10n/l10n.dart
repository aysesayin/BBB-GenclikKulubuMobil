import 'package:flutter/widgets.dart';

import '../core/utils/formatters.dart';
import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';

extension L10nX on BuildContext {
  /// Tüm arayüz metinleri: `context.l10n.tabExplore`.
  AppLocalizations get l10n => AppLocalizations.of(this);

  /// Etkin dilin kuralıyla büyük harf: Türkçede "bugün" → "BUGÜN", İngilizcede "solution" → "SOLUTION".
  /// Dil yoksa (ör. yerelleştirmesiz test) Türkçe sayılır.
  String upper(String s) => upperIn(s, Localizations.maybeLocaleOf(this)?.languageCode ?? 'tr');
}
