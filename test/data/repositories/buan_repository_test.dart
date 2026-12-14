import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/buan_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockService extends Mock implements BuanService {}

/// Oturum denetleyicisinin yerine: kullanıcı kimliği ve her değişiklikte bildirim.
class _Session extends ChangeNotifier {
  String? userId = 'v1';

  void change(String? id) {
    userId = id;
    notifyListeners();
  }
}

void main() {
  late _MockService service;
  late _Session session;
  late BuanRepositoryImpl repo;

  setUp(() {
    service = _MockService();
    session = _Session();
    repo = BuanRepositoryImpl(service, session: session, userId: () => session.userId);
    when(() => service.giftBalance()).thenAnswer((_) async => const Success(800));
  });

  test('kullanıcı değişince (çıkış, başka hesap) paylaşılan bakiye silinir; aynı kullanıcıda korunur', () async {
    await repo.loadGiftBalance();
    expect(repo.balance.value, 800);
    session.change('v1'); // profil güncellemesi: aynı kullanıcı
    expect(repo.balance.value, 800);
    session.change(null); // çıkış
    expect(repo.balance.value, isNull);

    session.change('v2');
    await repo.loadGiftBalance();
    expect(repo.balance.value, 800);
    session.change('v3'); // başka hesapla giriş
    expect(repo.balance.value, isNull);
  });

  test('yanıt gelmeden çıkış yapılırsa önceki kullanıcının bakiyesi yazılmaz', () async {
    final pending = Completer<ApiResult<int>>();
    when(() => service.giftBalance()).thenAnswer((_) => pending.future);
    final load = repo.loadGiftBalance();
    session.change(null);
    pending.complete(const Success(800));
    await load;
    expect(repo.balance.value, isNull);
  });
}
