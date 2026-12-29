// Altı dillik hazır metin ve tarih verisi (lib/l10n/flutter_texts.dart), Flutter'ın yaklaşık 80 dillik özgününün aynısı mı?
import 'package:bbb_genclik_kulubu_app/core/theme/locale_controller.dart';
import 'package:bbb_genclik_kulubu_app/l10n/flutter_texts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/generated/date_data.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
// ignore: implementation_imports
import 'package:flutter_localizations/src/l10n/generated_date_localizations.dart' as flutter_dates;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbols.dart';
import 'package:intl/intl.dart';

void main() {
  final d = DateTime(2026, 2, 3, 18, 5, 9);

  test('tarih verisi Flutter\'ınkiyle aynı ve uygulamanın her dili var', () {
    expect(dateData.keys.toSet(), LocaleController.supported.toSet());
    for (final MapEntry(key: code, value: (symbols, patterns)) in dateData.entries) {
      // AVAILABLEFORMATS: intl'in kullanmadığı alan (biri null, öteki boş).
      Map<String, Object?> of(DateSymbols s) => s.serializeToMap()..remove('AVAILABLEFORMATS');
      expect(of(DateSymbols.deserializeFromMap(symbols)), of(flutter_dates.dateSymbols[code]!), reason: code);
      expect(patterns, flutter_dates.datePatterns[code], reason: code);
    }
  });

  test('her dilde Flutter\'ın sınıfları, aynı çıktıyla', () async {
    // Önce bizimki: tarih verisini Flutter yüklemeden de çalışmalı.
    final own = {
      for (final c in LocaleController.supported) c: [for (final t in flutterTextDelegates) await t.load(Locale(c))],
    };
    List<String> material(MaterialLocalizations m) => [
      m.formatYear(d), m.formatCompactDate(d), m.formatShortDate(d), m.formatMediumDate(d), m.formatFullDate(d),
      m.formatMonthYear(d), m.formatShortMonthDay(d), m.formatDecimal(1234567), m.formatHour(const TimeOfDay(hour: 18, minute: 5)),
      m.formatMinute(const TimeOfDay(hour: 18, minute: 5)), m.formatTimeOfDay(const TimeOfDay(hour: 8, minute: 5)),
      '${m.narrowWeekdays}', '${m.firstDayOfWeekIndex}', '${m.parseCompactDate(m.formatCompactDate(d))}',
      m.okButtonLabel, m.cancelButtonLabel, m.backButtonTooltip, m.selectedRowCountTitle(3), m.licensesPageTitle, m.pageRowsInfoTitle(1, 2, 3, false),
    ];
    List<String> cupertino(CupertinoLocalizations m) => [
      m.datePickerYear(2026), m.datePickerMonth(2), m.datePickerStandaloneMonth(2), m.datePickerDayOfMonth(3, 2),
      m.datePickerMediumDate(d), m.datePickerHour(18), '${m.datePickerHourSemanticsLabel(18)}', m.datePickerMinute(5),
      '${m.datePickerMinuteSemanticsLabel(5)}', m.timerPickerHour(8), m.timerPickerMinute(5), m.timerPickerSecond(9),
      '${m.timerPickerHourLabel(2)}', m.pasteButtonLabel, m.modalBarrierDismissLabel, '${m.datePickerDateOrder}', m.tabSemanticsLabel(tabIndex: 1, tabCount: 2),
    ];
    for (final c in LocaleController.supported) {
      final l = Locale(c);
      final theirs = [
        await GlobalMaterialLocalizations.delegate.load(l),
        await GlobalCupertinoLocalizations.delegate.load(l),
        await GlobalWidgetsLocalizations.delegate.load(l),
      ];
      expect([for (final t in own[c]!) t.runtimeType], [for (final t in theirs) t.runtimeType], reason: c);
      expect(material(own[c]![0]! as MaterialLocalizations), material(theirs[0] as MaterialLocalizations), reason: c);
      expect(cupertino(own[c]![1]! as CupertinoLocalizations), cupertino(theirs[1] as CupertinoLocalizations), reason: c);
      expect((own[c]![2]! as WidgetsLocalizations).textDirection, (theirs[2] as WidgetsLocalizations).textDirection, reason: c);
    }
  });

  test('uygulamanın dillerinden başkası yüklenmez; dil verilmeden de tarih yazılır', () {
    expect([for (final t in flutterTextDelegates) t.isSupported(const Locale('fr'))], [false, false, false]);
    expect([for (final l in AppLocalizations.supportedLocales) flutterTextDelegates.every((t) => t.isSupported(l))], everyElement(isTrue));
    initializeDates();
    expect(DateFormat('yyyy-MM-dd').format(d), '2026-02-03');
  });
}
