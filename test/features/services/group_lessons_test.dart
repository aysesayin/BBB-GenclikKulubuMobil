import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/cart_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/services/widgets/group_format.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gruplu programda kişi yalnız kendi grubunun derslerine gelir: programın ders tarihleri gruba göre bölünür ve
/// özet "Gruba göre 6–8 ders" olur (programın 14 dersi değil).
void main() {
  // Canlı Cimnastik Spor Okulu (5. dönem) biçiminde: dersler Sal, Per, Cmt, Paz; gruplar Sal-Per ya da Cmt-Paz.
  final program = <String, dynamic>{
    'id': 'p1',
    'dersTarihleri': [
      '2027-02-02', '2027-01-30', '2027-01-31', '2027-02-04', '2027-02-06', '2027-02-07', '2027-02-09', //
      '2027-02-11', '2027-02-13', '2027-02-14', '2027-02-16', '2027-02-18', '2027-02-20', '2027-02-21',
    ],
    'gruplar': [
      {'grupId': 'g1', 'ad': 'Salı–Perşembe 11:00–12:00 · 4–6 yaş', 'dersGunleri': [2, 4], 'baslangicSaati': '11:00:00', 'bitisSaati': '12:00:00', 'kalanKontenjan': 20, 'yasMin': 4, 'yasMaks': 6},
      {'grupId': 'g2', 'ad': 'Cumartesi–Pazar 12:00–13:00 · 7–9 yaş', 'dersGunleri': [6, 7], 'baslangicSaati': '12:00:00', 'bitisSaati': '13:00:00', 'kalanKontenjan': 25, 'yasMin': 7, 'yasMaks': 9},
      {'grupId': 'g3', 'ad': 'Tek gün', 'dersGunleri': <int>[], 'tarih': '2027-03-01', 'kalanKontenjan': 5},
    ],
  };

  test('programın ders tarihleri grubun günlerine göre bölünür; tek tarihli grubun dersi o gün', () {
    final groups = ProgramApplicationMappers.application(program).groups;
    final weekdays = groups[0].lessonDates.map((d) => d.weekday).toSet();
    expect(groups[0].lessonDates, hasLength(6));
    expect(weekdays, {2, 4});
    expect(groups[1].lessonDates, hasLength(8));
    expect(groups[1].lessonDates.first, DateTime(2027, 1, 30)); // sıralı
    expect(groups[2].lessonDates, [DateTime(2027, 3, 1)]);
    // Ders tarihi vermeyen program: grupların dersi bilinmez (uydurma sayı yok).
    expect(ProgramApplicationMappers.application({...program, 'dersTarihleri': null}).groups.first.lessonDates, isEmpty);
  });

  test('ders sayısı ve gün seçenekleri gruplardan', () {
    final l = lookupAppLocalizations(const Locale('tr'));
    final groups = ProgramApplicationMappers.application(program).groups.take(2).toList();
    expect(GroupFormat.lessonCount(l, groups), 'Seansa göre 6–8 ders');
    expect(GroupFormat.lessonCount(l, [groups[1]]), '8 ders');
    expect(GroupFormat.daySets(groups), [
      [2, 4],
      [6, 7],
    ]);
    expect(GroupFormat.timeSummary(l, groups), 'Saat seansa göre');
    expect(GroupFormat.timeSummary(l, [groups[0]]), '11:00–12:00');
    expect(GroupFormat.rhythm(l, groups[1]), 'Haftada 2 gün · 8 ders');
  });
}
