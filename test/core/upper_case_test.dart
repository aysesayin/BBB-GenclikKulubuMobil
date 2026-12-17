import 'package:bbb_genclik_kulubu_app/core/utils/formatters.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/history/widgets/history_widgets.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Büyük harf etkin dile bakar: Türkçede i → İ, İngilizcede i → I ("SOLUTİON" hatası).
void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
  });

  group('upperIn', () {
    test('Türkçe: i → İ, ı → I', () {
      expect(upperIn('istanbul ılık', 'tr'), 'İSTANBUL ILIK');
      expect(upperIn('günün çözümü', 'tr_TR'), 'GÜNÜN ÇÖZÜMÜ');
      expect(upperIn('yeni', 'tr-TR'), 'YENİ');
    });

    test('İngilizce: düz büyük harf, İ yok', () {
      expect(upperIn('Solution', 'en'), 'SOLUTION');
      expect(upperIn('This week', 'en_US'), 'THIS WEEK');
      expect(upperIn('Theme of the day · in', 'en'), isNot(contains('İ')));
    });
  });

  group('Fmt.monthShort', () {
    test('Türkçe kısaltma Türkçe büyür', () => expect(Fmt.monthShort(DateTime(2026, 4, 5)), 'NİS'));
    test('İngilizce kısaltma düz büyür', () => expect(Fmt.monthShort(DateTime(2026, 4, 5), 'en'), 'APR'));
  });

  group('context.upper', () {
    testWidgets('Türkçe dilde i → İ', (t) async {
      expect(await _upperUnder(t, const Locale('tr'), 'solution'), 'SOLUTİON');
      expect(await _upperUnder(t, const Locale('tr'), 'kayıt'), 'KAYIT');
    });

    testWidgets('İngilizce dilde i → I', (t) async {
      expect(await _upperUnder(t, const Locale('en'), 'solution'), 'SOLUTION');
      expect(await _upperUnder(t, const Locale('en'), 'This week'), 'THIS WEEK');
    });

    testWidgets('dil yoksa Türkçe sayılır', (t) async {
      late String out;
      await t.pumpWidget(
        Builder(
          builder: (context) {
            out = context.upper('yeni');
            return const SizedBox();
          },
        ),
      );
      expect(out, 'YENİ');
    });
  });

  group('BU\'AN geçmişi gün başlığı', () {
    final now = DateTime(2026, 4, 20);

    testWidgets('Türkçe', (t) async {
      expect(await _dayLabel(t, const Locale('tr'), DateTime(2026, 4, 19), now), 'DÜN');
      expect(await _dayLabel(t, const Locale('tr'), DateTime(2026, 4, 5), now), '5 NİSAN');
    });

    testWidgets('İngilizce: "APRIL", "APRİL" değil', (t) async {
      expect(await _dayLabel(t, const Locale('en'), DateTime(2026, 4, 19), now), 'YESTERDAY');
      expect(await _dayLabel(t, const Locale('en'), DateTime(2026, 4, 5), now), 'APRIL 5');
    });
  });
}

Future<String> _upperUnder(WidgetTester t, Locale locale, String text) =>
    _read(t, locale, (context) => context.upper(text));

Future<String> _dayLabel(WidgetTester t, Locale locale, DateTime day, DateTime now) =>
    _read(t, locale, (context) => historyDayLabel(context, day, now: now));

/// Verilen dilde kurulan bir context'te [read]'in sonucu.
Future<String> _read(WidgetTester t, Locale locale, String Function(BuildContext) read) async {
  String? out;
  await t.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) {
          out = read(context);
          return const SizedBox();
        },
      ),
    ),
  );
  await t.pump();
  return out!;
}
