import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/theme/app_typography.dart';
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

    test('$days ardışık gün: seçilen kelime o günün başka bir grubunun üye listesinde yok', () {
      for (var d = start; d < start + days; d++) {
        final p = GroupBank.daily(d);
        for (final g in p.groups) {
          for (final o in p.groups) {
            if (identical(o, g)) continue;
            for (final w in g.words) {
              expect(o.category.members, isNot(contains(w)), reason: 'gün $d: "$w" (${g.category.id}) ${o.category.id} grubuna da uyar');
            }
          }
        }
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
    test('kimlikler tek; her zorlukta en az 4 grup; grupta en az 4 farklı kelime, başlıklar dolu', () {
      final ids = [for (final c in GroupBank.categories) c.id];
      expect(ids.toSet(), hasLength(ids.length));
      for (var lv = 0; lv < GroupBank.groupCount; lv++) {
        expect(GroupBank.categories.where((c) => c.level == lv), hasLength(greaterThanOrEqualTo(4)), reason: 'zorluk $lv');
      }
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

    test('karıştırılabilecek gruplar aynı zorlukta (aynı gün çıkmaz)', () {
      int level(String id) => GroupBank.categories.firstWhere((c) => c.id == id).level;
      // Camilerin ve hanların çoğu UNESCO alanında.
      expect(level('camiler'), level('unesco'));
      expect(level('hanlar'), level('unesco'));
      // "Osman Gazi" / "Orhan Gazi" ilçe adı (Osmangazi, Orhangazi) sanılabilir.
      expect(level('padisahlar'), level('ilceler'));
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
