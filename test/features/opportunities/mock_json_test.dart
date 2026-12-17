import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/data/models/card/digital_card.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/opportunity.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// assets/mock dosyaları modellere hatasız çözülmeli (mock demo güvencesi).
void main() {
  Object? data(String name) => (jsonDecode(File('assets/mock/$name').readAsStringSync()) as Map)['data'];

  const ids = ['opp-burulas', 'opp-extrempark', 'opp-kitapduragi', 'opp-teleferik', 'opp-dilokulu', 'opp-kafe'];

  test('liste + kategoriler', () {
    final list = Json.list(data('opportunities.json'), Opportunity.fromJson);
    // İlk altısı tasarım örnekleri; ardından iş ortakları listesinden (Excel) eklenen fırsatlar.
    expect(list.take(ids.length).map((o) => o.id), ids);
    expect(list.map((o) => o.id).toSet(), hasLength(list.length));
    final categories = {for (final c in Json.list(data('opportunities.categories.json'), OpportunityCategory.fromJson)) c.id};
    for (final o in list) {
      expect(categories, contains(o.categoryId), reason: o.id);
      final d = OpportunityDetail.fromJson(Json.map(data('opportunities.${o.id}.json')));
      expect(d.summary.id, o.id);
      final c = ClaimResult.fromJson(Json.map(data('opportunities.${o.id}.claim.post.json')));
      expect(c.opportunityId, o.id);
      expect(c.type == ClaimType.code ? c.code : c.pin, isNotNull, reason: o.id);
    }
    expect(Json.list(data('opportunities.categories.json'), OpportunityCategory.fromJson), isNotEmpty);
  });

  test('detay + yakalama her fırsat için', () {
    for (final id in ids) {
      final d = OpportunityDetail.fromJson(Json.map(data('opportunities.$id.json')));
      expect(d.summary.id, id);
      final c = ClaimResult.fromJson(Json.map(data('opportunities.$id.claim.post.json')));
      expect(c.opportunityId, id);
      // Tasarım (C2/C3): mock'ta her fırsat +100 BUAN; 3. adım tutarı söyler.
      expect(d.buanReward, 100);
      expect(c.buanReward, 100);
      expect(d.steps.last, contains('+100 BUAN'));
      expect(c.type == ClaimType.code ? c.code : c.pin, isNotNull);
    }
    expect(OpportunityDetail.fromJson(Json.map(data('opportunities.opp-dilokulu.json'))).eligible, isFalse);
  });

  test('cüzdan', () {
    final mine = Json.list(data('opportunities.mine.json'), WalletItem.fromJson);
    expect(mine.where((w) => w.status == WalletStatus.active).every((w) => w.claim != null), isTrue);
    expect(mine.where((w) => w.status == WalletStatus.used).every((w) => w.buanEarned == 100), isTrue);
  });

  test('kart, token, check-in', () {
    final card = DigitalCard.fromJson(Json.map(data('users.me.card.json')));
    expect(card.maskedTckn, '1234*****90');
    // Kartın kullanıcı kodu profildekiyle aynı (demo hesabı tek kişi).
    expect(card.displayUserCode, 'K7M2-X9PA');
    expect(UserProfile.fromJson(Json.map(data('users.me.json'))).displayUserCode, card.displayUserCode);
    expect(CardToken.fromJson(Json.map(data('users.me.card.token.json'))).pin, hasLength(4));
    expect(QrCheckInResult.fromJson(Json.map(data('buan.qr-checkin.post.json'))).buan, 300);
  });
}
