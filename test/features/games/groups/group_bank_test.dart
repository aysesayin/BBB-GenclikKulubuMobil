import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/theme/app_typography.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/formatters.dart' show trLower;
import 'package:bbb_genclik_kulubu_app/features/games/groups/data/group_bank.dart';
import 'package:bbb_genclik_kulubu_app/features/games/groups/view/groups_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = dayNumberOf(DateTime(2026, 12, 16));
  const days = 800;

  group('GroupBank.daily', () {
    test('$days ardışık gün: her zorluktan bir grup, grupta 4 farklı kelime, toplam 16 farklı kelime', () {
      for (var d = start; d < start + days; d++) {
        final p = GroupBank.daily(d);
        expect(p.groups, hasLength(GroupBank.groupCount), reason: 'gün $d');
        expect([for (final g in p.groups) g.category.level], [0, 1, 2, 3], reason: 'gün $d: zorluk sırası');
        for (final g in p.groups) {
          expect(g.words, hasLength(GroupBank.groupSize), reason: 'gün $d ${g.category.id}');
          expect(g.words.toSet(), hasLength(GroupBank.groupSize), reason: 'gün $d ${g.category.id}: tekrar');
          expect(g.category.members, containsAll(g.words), reason: 'gün $d ${g.category.id}: üye olmayan kelime');
        }
        final all = [for (final g in p.groups) ...g.words];
        expect(all.toSet(), hasLength(16), reason: 'gün $d: 16 farklı kelime');
        expect(p.board, unorderedEquals(all), reason: 'gün $d: tahta grupların kelimeleri');
        for (final w in all) {
          expect(p.groupOf(w), isNonNegative);
        }
      }
    });

    test('$days ardışık gün: seçilen kelime o günün başka bir grubunun üye ya da benzer listesinde yok', () {
      for (var d = start; d < start + days; d++) {
        final p = GroupBank.daily(d);
        for (final g in p.groups) {
          for (final o in p.groups) {
            if (identical(o, g)) continue;
            for (final w in g.words) {
              expect(o.category.members, isNot(contains(w)), reason: 'gün $d: "$w" (${g.category.id}) ${o.category.id} grubuna da uyar');
              expect(o.category.lookalikes, isNot(contains(w)), reason: 'gün $d: "$w" (${g.category.id}) ${o.category.id} grubuna uyar sanılır');
            }
          }
        }
      }
    });

    test('$days ardışık gün: bir grup ${GroupBank.cooldownDays} gün içinde yeniden çıkmaz (17 Aralık\'ın grupları da sayılır)', () {
      final last = <String, int>{};
      for (var d = GroupBank.frozenDay; d < GroupBank.frozenDay + days; d++) {
        for (final g in GroupBank.daily(d).groups) {
          final id = g.category.id;
          if (last[id] case final l?) expect(d - l, greaterThan(GroupBank.cooldownDays), reason: 'gün $d: $id ${d - l} gün önce de çıktı');
          last[id] = d;
        }
      }
    });

    test('$days ardışık gün: grubun kelimeleri döner (en az 6 üyeli grupta art arda iki çıkışta aynı 4 kelime yok)', () {
      final lastWords = <String, Set<String>>{};
      for (var d = GroupBank.frozenDay; d < GroupBank.frozenDay + days; d++) {
        for (final g in GroupBank.daily(d).groups) {
          final id = g.category.id;
          if (g.category.members.length >= 6 && lastWords[id] != null) {
            expect(g.words.toSet(), isNot(lastWords[id]), reason: 'gün $d: $id aynı kelimelerle döndü');
          }
          lastWords[id] = g.words.toSet();
        }
      }
    });

    test('17 Aralık 2026: güncellemeden önceki bulmaca aynen (kayıtlı ilerlemenin imzası tutsun)', () {
      expect(dayNumberOf(DateTime(2026, 12, 17)), GroupBank.frozenDay);
      final p = GroupBank.daily(GroupBank.frozenDay);
      expect([for (final g in p.groups) g.category.id], ['padisahlar', 'unesco', 'kaplicalar', 'eski-adlar']);
      // GroupsViewModel._signature ile aynı biçim.
      expect(
        [for (final g in p.groups) g.words.join(',')].join('|'),
        'Çelebi Mehmed,Yıldırım Bayezid,Osman Gazi,II. Murad|Cumalıkızık,Muradiye Külliyesi,Hanlar Bölgesi,Yıldırım Külliyesi|'
        'Kükürtlü,Oylat,Çekirge,Yeni Kaplıca|Keşiş Dağı,Prusa,Kios,Mihaliç',
      );
      expect(p.board, [
        ...['Muradiye Külliyesi', 'Çekirge', 'Kükürtlü', 'Kios', 'Yıldırım Külliyesi', 'Yıldırım Bayezid', 'Keşiş Dağı', 'Yeni Kaplıca'],
        ...['Cumalıkızık', 'Çelebi Mehmed', 'II. Murad', 'Oylat', 'Prusa', 'Hanlar Bölgesi', 'Mihaliç', 'Osman Gazi'],
      ]);
      expect(GroupBank.daily(GroupBank.frozenDay + 1).board, isNot(p.board));
    });

    test('zorlukta dinlenmiş grup yoksa en uzun süredir çıkmayan seçilir', () {
      const bank = [
        GroupCategory(id: 'a1', level: 0, titleTr: 'A', titleEn: 'A', members: ['a1', 'a2', 'a3', 'a4']),
        GroupCategory(id: 'a2', level: 0, titleTr: 'A', titleEn: 'A', members: ['a5', 'a6', 'a7', 'a8']),
        GroupCategory(id: 'b1', level: 1, titleTr: 'B', titleEn: 'B', members: ['b1', 'b2', 'b3', 'b4']),
        GroupCategory(id: 'b2', level: 1, titleTr: 'B', titleEn: 'B', members: ['b5', 'b6', 'b7', 'b8']),
        GroupCategory(id: 'b3', level: 1, titleTr: 'B', titleEn: 'B', members: ['b9', 'b10', 'b11', 'b12']),
        GroupCategory(id: 'c', level: 2, titleTr: 'C', titleEn: 'C', members: ['c1', 'c2', 'c3', 'c4']),
        GroupCategory(id: 'd', level: 3, titleTr: 'D', titleEn: 'D', members: ['d1', 'd2', 'd3', 'd4']),
      ];
      String idOn(int d, int level) => GroupBank.daily(d, bank: bank).groups[level].category.id;
      const from = GroupBank.frozenDay;
      for (var d = from + 2; d < from + 40; d++) {
        expect(idOn(d, 0), isNot(idOn(d - 1, 0)), reason: 'gün $d: iki gruplu zorlukta sırayla');
      }
      for (var d = from + 3; d < from + 40; d++) {
        expect({idOn(d - 2, 1), idOn(d - 1, 1), idOn(d, 1)}, hasLength(3), reason: 'gün $d: üç gruplu zorlukta sırayla');
      }
    });

    test('$days ardışık gün: aynı gün hep aynı bulmaca; günler değişir, her grup bir gün çıkar', () {
      final seen = <String>{};
      final distinct = <String>{};
      for (var d = start; d < start + days; d++) {
        final a = GroupBank.daily(d), b = GroupBank.daily(d);
        expect([for (final g in a.groups) g.category.id], [for (final g in b.groups) g.category.id]);
        expect([for (final g in a.groups) g.words], [for (final g in b.groups) g.words]);
        expect(a.board, b.board, reason: 'gün $d: diziliş de aynı');
        seen.addAll([for (final g in a.groups) g.category.id]);
        distinct.add(a.board.join('|'));
      }
      expect(seen, {for (final c in GroupBank.categories) c.id}, reason: 'hiç çıkmayan grup var');
      expect(distinct.length, greaterThan(days * 9 ~/ 10), reason: 'günler çoğunlukla farklı olmalı');
    });

    test('ortak kelime iki grubu da aynı gün dışarıda bırakır', () {
      const bank = [
        GroupCategory(id: 'a', level: 0, titleTr: 'A', titleEn: 'A', members: ['a1', 'a2', 'a3', 'a4', 'ortak']),
        GroupCategory(id: 'b', level: 1, titleTr: 'B', titleEn: 'B', members: ['b1', 'b2', 'b3', 'b4', 'ortak']),
        GroupCategory(id: 'c', level: 2, titleTr: 'C', titleEn: 'C', members: ['c1', 'c2', 'c3', 'c4']),
        GroupCategory(id: 'd', level: 3, titleTr: 'D', titleEn: 'D', members: ['d1', 'd2', 'd3', 'd4']),
      ];
      for (var d = 0; d < 50; d++) {
        expect(GroupBank.daily(d, bank: bank).board, isNot(contains('ortak')));
      }
    });

    test('benzer kelime, benzediği grup tahtadayken kendi grubunda kullanılmaz', () {
      const bank = [
        GroupCategory(id: 'a', level: 0, titleTr: 'A', titleEn: 'A', members: ['a1', 'a2', 'a3', 'a4', 'çam']),
        GroupCategory(id: 'b', level: 1, titleTr: 'B', titleEn: 'B', members: ['b1', 'b2', 'b3', 'b4'], lookalikes: ['çam']),
        GroupCategory(id: 'c', level: 2, titleTr: 'C', titleEn: 'C', members: ['c1', 'c2', 'c3', 'c4']),
        GroupCategory(id: 'd', level: 3, titleTr: 'D', titleEn: 'D', members: ['d1', 'd2', 'd3', 'd4']),
      ];
      for (var d = 0; d < 50; d++) {
        expect(GroupBank.daily(d, bank: bank).board, isNot(contains('çam')));
      }
    });

    test('kurulamayan banka hata verir', () {
      const bank = [
        GroupCategory(id: 'a', level: 0, titleTr: 'A', titleEn: 'A', members: ['x1', 'x2', 'x3', 'x4']),
        GroupCategory(id: 'b', level: 1, titleTr: 'B', titleEn: 'B', members: ['x1', 'x2', 'x3', 'x4']),
        GroupCategory(id: 'c', level: 2, titleTr: 'C', titleEn: 'C', members: ['c1', 'c2', 'c3', 'c4']),
        GroupCategory(id: 'd', level: 3, titleTr: 'D', titleEn: 'D', members: ['d1', 'd2', 'd3', 'd4']),
      ];
      expect(() => GroupBank.daily(1, bank: bank), throwsStateError);
    });
  });

  group('kelime bankası', () {
    test('en az 40 grup; kimlikler tek; her zorlukta bekleme süresinden çok grup; grupta en az 4 farklı kelime, başlıklar dolu', () {
      final ids = [for (final c in GroupBank.categories) c.id];
      expect(ids.toSet(), hasLength(ids.length));
      expect(ids, hasLength(greaterThanOrEqualTo(40)));
      for (var lv = 0; lv < GroupBank.groupCount; lv++) {
        // Bir zorluktan her gün bir grup çıkar: 14 gün beklemenin tutması için en az 15, seçim payı için 16.
        expect(GroupBank.categories.where((c) => c.level == lv), hasLength(greaterThan(GroupBank.cooldownDays + 1)), reason: 'zorluk $lv');
      }
      // Grupların çoğu en az 6 kelimeli (kelimeler dönsün); 4-5 kelimeliler bilerek az (teleferik istasyonları 4 tane).
      expect(GroupBank.categories.where((c) => c.members.length < 6).map((c) => c.id), unorderedEquals(['kis', 'kaplicalar', 'teleferik', 'koyler']));
      for (final c in GroupBank.categories) {
        expect(c.members.toSet(), hasLength(c.members.length), reason: '${c.id}: tekrar eden kelime');
        expect(c.members.length, greaterThanOrEqualTo(GroupBank.groupSize), reason: c.id);
        expect(c.titleTr.trim(), isNotEmpty);
        expect(c.titleEn.trim(), isNotEmpty);
        for (final w in c.members) {
          expect(w, w.trim(), reason: '${c.id}: "$w" başında/sonunda boşluk');
          expect(w.split(' ').length, lessThanOrEqualTo(3), reason: '${c.id}: "$w" çok uzun');
        }
      }
    });

    test('iki grupta yazılı kelime farklı zorluklarda (aynı zorluktakiler zaten aynı gün çıkmaz)', () {
      final owner = <String, GroupCategory>{};
      for (final c in GroupBank.categories) {
        for (final w in c.members) {
          final o = owner[w];
          if (o != null) expect(o.level, isNot(c.level), reason: '"$w": ${o.id} ve ${c.id} aynı zorlukta, ortak yazmak gereksiz');
          owner[w] = c;
        }
      }
    });

    test('benzer kelime: başka zorluktaki bir grubun üyesi, kendi grubunda yok', () {
      for (final c in GroupBank.categories) {
        expect(c.lookalikes.toSet(), hasLength(c.lookalikes.length), reason: c.id);
        for (final w in c.lookalikes) {
          expect(c.members, isNot(contains(w)), reason: '${c.id}: "$w" hem üye hem benzer');
          final owners = GroupBank.categories.where((o) => o.level != c.level && o.members.contains(w));
          expect(owners, isNotEmpty, reason: '${c.id}: "$w" başka zorlukta hiçbir grupta yok, benzer yazmak gereksiz');
        }
      }
    });

    test('karıştırılabilecek gruplar aynı zorlukta (aynı gün çıkmaz)', () {
      int level(String id) => GroupBank.categories.firstWhere((c) => c.id == id).level;
      void same(List<String> ids, String why) => expect({for (final id in ids) level(id)}, hasLength(1), reason: why);
      // Camilerin ve hanların çoğu UNESCO alanında.
      expect(level('camiler'), level('unesco'));
      expect(level('hanlar'), level('unesco'));
      // "Osman Gazi" / "Orhan Gazi" ilçe adı (Osmangazi, Orhangazi) sanılabilir.
      expect(level('padisahlar'), level('ilceler'));
      same(['koyler', 'unesco'], 'Cumalıkızık köy');
      same(['sular', 'goller'], 'Uluabat, İznik Türkiye gölü');
      same(['italyan', 'hamur', 'tatlilar', 'kahve'], 'pizza hamur işi, tiramisu tatlı, espresso İtalyan');
      same(['diller', 'kod', 'matematik'], 'fonksiyon, değişken, algoritma');
      same(['satranc', 'iskambil'], 'oyun taşları ve kartlar');
      same(['telli', 'uflemeli'], 'çalgılar');
      same(['cicekler', 'agaclar', 'ilceler'], 'bitkiler; Nilüfer çiçek');
      same(['kis', 'top-sporlari'], 'sporlar');
      same(['karagoz', 'muzeler'], 'Karagöz Müzesi');
    });

    test('tersten de aynı okunan kelimeler başka zorlukta yalnız o grupta da yazılı', () {
      final pal = GroupBank.categories.firstWhere((c) => c.id == 'palindrom');
      bool isPalindrome(String w) {
        final letters = trLower(w).replaceAll(RegExp(r'[^a-zçğıöşüâîû]'), '');
        return letters.length >= 3 && letters == letters.split('').reversed.join();
      }

      expect(pal.members.where((w) => !isPalindrome(w)), isEmpty);
      for (final c in GroupBank.categories.where((c) => c.level != pal.level)) {
        for (final w in c.members.where(isPalindrome)) {
          expect([...pal.members, ...pal.lookalikes], contains(w), reason: '${c.id}: "$w" tersten de aynı');
        }
      }
    });

    test('il adı olan kelimeler başka zorlukta yalnız il grubunda da yazılı', () {
      const iller = {
        'Adana', 'Adıyaman', 'Afyonkarahisar', 'Ağrı', 'Aksaray', 'Amasya', 'Ankara', 'Antalya', 'Ardahan', 'Artvin', 'Aydın',
        'Balıkesir', 'Bartın', 'Batman', 'Bayburt', 'Bilecik', 'Bingöl', 'Bitlis', 'Bolu', 'Burdur', 'Bursa', 'Çanakkale',
        'Çankırı', 'Çorum', 'Denizli', 'Diyarbakır', 'Düzce', 'Edirne', 'Elazığ', 'Erzincan', 'Erzurum', 'Eskişehir',
        'Gaziantep', 'Giresun', 'Gümüşhane', 'Hakkâri', 'Hatay', 'Iğdır', 'Isparta', 'İstanbul', 'İzmir', 'Kahramanmaraş',
        'Karabük', 'Karaman', 'Kars', 'Kastamonu', 'Kayseri', 'Kırıkkale', 'Kırklareli', 'Kırşehir', 'Kilis', 'Kocaeli',
        'Konya', 'Kütahya', 'Malatya', 'Manisa', 'Mardin', 'Mersin', 'Muğla', 'Muş', 'Nevşehir', 'Niğde', 'Ordu', 'Osmaniye',
        'Rize', 'Sakarya', 'Samsun', 'Siirt', 'Sinop', 'Sivas', 'Şanlıurfa', 'Şırnak', 'Tekirdağ', 'Tokat', 'Trabzon',
        'Tunceli', 'Uşak', 'Van', 'Yalova', 'Yozgat', 'Zonguldak',
      };
      expect(iller, hasLength(81));
      final il = GroupBank.categories.firstWhere((c) => c.id == 'il-anlam');
      expect(il.members.where((w) => !iller.contains(w)), isEmpty);
      for (final c in GroupBank.categories.where((c) => c.level != il.level)) {
        for (final w in c.members.where(iller.contains)) {
          expect([...il.members, ...il.lookalikes], contains(w), reason: '${c.id}: "$w" il adı');
        }
      }
    });
  });

  group('karoya sığma', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final loader = FontLoader(AppFonts.body)
        ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-900.ttf').readAsBytesSync())));
      await loader.load();
    });

    test('twoLines: çok sözcüklü kelime ortadan bölünür; kısa kelime ve sıra sayısı bölünmez', () {
      expect(twoLines('Kan'), 'Kan');
      expect(twoLines('Snowboard'), 'Snowboard');
      expect(twoLines('Ulu Cami'), 'Ulu\nCami');
      expect(twoLines('Osman Gazi'), 'Osman\nGazi');
      expect(twoLines('Kemalpaşa tatlısı'), 'Kemalpaşa\ntatlısı');
      expect(twoLines('Tuzsuz Deli Bekir'), 'Tuzsuz\nDeli Bekir');
      expect(twoLines('Orhan Gazi Külliyesi'), 'Orhan Gazi\nKülliyesi');
      expect(twoLines('Yeşil-beyaz'), 'Yeşil-\nbeyaz');
      expect(twoLines('II. Murad'), 'II. Murad');
      expect(twoLines('I. Murad'), 'I. Murad');
    });

    // 360 dp ekranda karonun yazı alanı ~64 px; 15 px Nunito 900'de en uzun satır 90 px'i geçmesin (en az ~%70 ölçek).
    test('her kelimenin her satırı 15 px kalın yazıda 90 px\'e sığar', () {
      final tooWide = <String>[];
      for (final c in GroupBank.categories) {
        for (final w in c.members) {
          final tp = TextPainter(
            text: TextSpan(text: twoLines(w), style: AppTypography.body(15, weight: FontWeight.w900, height: 1.15)),
            textDirection: TextDirection.ltr,
          )..layout();
          if (tp.width > 90 || tp.computeLineMetrics().length > 2) tooWide.add('$w (${tp.width.toStringAsFixed(0)} px)');
          tp.dispose();
        }
      }
      expect(tooWide, isEmpty);
    });
  });
}
