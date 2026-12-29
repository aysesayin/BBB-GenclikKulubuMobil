import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_custom.dart';
import 'package:intl/date_symbols.dart';
import 'package:intl/intl.dart';

import 'generated/date_data.dart';

/// Flutter'ın hazır metinleri (düğme, takvim, ekran okuyucu) ve tarih adları, yalnız uygulamanın dillerinde.
///
/// `GlobalMaterialLocalizations.delegate` ve intl'in `initializeDateFormatting`'i yaklaşık 80 dilin verisini pakete
/// alır. Buradakiler aynı sınıfları, aynı değerlerle yalnız altı dil için kurar (bkz. flutter_texts_test).
const flutterTextDelegates = <LocalizationsDelegate<Object?>>[_MaterialTexts(), _CupertinoTexts(), _WidgetsTexts()];

bool _datesReady = false;

/// Tarih adları ve kalıpları (`DateFormat`). Kaynak Flutter'ın kendi verisi; `tool/codegen.dart` üretir.
void initializeDates() {
  if (_datesReady) return;
  _datesReady = true;
  for (final MapEntry(key: code, value: (symbols, patterns)) in dateData.entries) {
    initializeDateFormattingCustom(locale: code, symbols: DateSymbols.deserializeFromMap(symbols), patterns: patterns);
  }
}

abstract class _Texts<T> extends LocalizationsDelegate<T> {
  const _Texts();

  T create(String code);

  @override
  bool isSupported(Locale locale) => dateData.containsKey(locale.languageCode);

  @override
  Future<T> load(Locale locale) {
    initializeDates();
    return SynchronousFuture(create(locale.languageCode));
  }

  @override
  bool shouldReload(_Texts<T> old) => false;
}

class _MaterialTexts extends _Texts<MaterialLocalizations> {
  const _MaterialTexts();

  @override
  MaterialLocalizations create(String code) {
    final build = switch (code) {
      'en' => MaterialLocalizationEn.new,
      'ar' => MaterialLocalizationAr.new,
      'de' => MaterialLocalizationDe.new,
      'ru' => MaterialLocalizationRu.new,
      'zh' => MaterialLocalizationZh.new,
      _ => MaterialLocalizationTr.new,
    };
    return build(
      fullYearFormat: DateFormat.y(code),
      compactDateFormat: DateFormat.yMd(code),
      shortDateFormat: DateFormat.yMMMd(code),
      mediumDateFormat: DateFormat.MMMEd(code),
      longDateFormat: DateFormat.yMMMMEEEEd(code),
      yearMonthFormat: DateFormat.yMMMM(code),
      shortMonthDayFormat: DateFormat.MMMd(code),
      decimalFormat: NumberFormat.decimalPattern(code),
      twoDigitZeroPaddedFormat: NumberFormat('00', code),
    );
  }
}

class _CupertinoTexts extends _Texts<CupertinoLocalizations> {
  const _CupertinoTexts();

  @override
  CupertinoLocalizations create(String code) {
    final build = switch (code) {
      'en' => CupertinoLocalizationEn.new,
      'ar' => CupertinoLocalizationAr.new,
      'de' => CupertinoLocalizationDe.new,
      'ru' => CupertinoLocalizationRu.new,
      'zh' => CupertinoLocalizationZh.new,
      _ => CupertinoLocalizationTr.new,
    };
    return build(
      fullYearFormat: DateFormat.y(code),
      dayFormat: DateFormat.d(code),
      weekdayFormat: DateFormat.E(code),
      mediumDateFormat: DateFormat.MMMEd(code),
      singleDigitHourFormat: DateFormat('HH', code),
      singleDigitMinuteFormat: DateFormat.m(code),
      doubleDigitMinuteFormat: DateFormat('mm', code),
      singleDigitSecondFormat: DateFormat.s(code),
      decimalFormat: NumberFormat.decimalPattern(code),
    );
  }
}

class _WidgetsTexts extends _Texts<WidgetsLocalizations> {
  const _WidgetsTexts();

  @override
  WidgetsLocalizations create(String code) => switch (code) {
    'en' => const WidgetsLocalizationEn(),
    'ar' => const WidgetsLocalizationAr(),
    'de' => const WidgetsLocalizationDe(),
    'ru' => const WidgetsLocalizationRu(),
    'zh' => const WidgetsLocalizationZh(),
    _ => const WidgetsLocalizationTr(),
  };
}
