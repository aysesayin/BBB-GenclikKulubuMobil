import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Canlı servis ve mapper'lar sunucu tarihini yalnız `core/utils/server_time.dart` ile okur (`parseAn` / `parseGun`).
/// Doğrudan `DateTime.parse` UTC değeri çevirmeden bırakır: ekranda saat 3 saat geri görünür.
///
/// Bilinçli istisnalar: dosya → (kullanım sayısı, gerekçe). Sayı tutmazsa test düşer.
const _allowed = <String, (int, String)>{
  'live_auth_service.dart': (1, 'access token bitişi: ekranda görünmez, UTC karşılaştırılır'),
  'mappers/child_access_mapper.dart': (1, 'çocuk çıkış isteği süresi bilerek UTC (ekran saati de UTC)'),
  'mappers/child_link_mapper.dart': (1, 'çocuk bağlama süreleri bilerek UTC (ekran saati de UTC)'),
  'mappers/child_management_mapper.dart': (1, 'çocuk yönetimi anları bilerek UTC (ekran saati de UTC)'),
  'mappers/content_mappers.dart': (1, 'DateOnly + TimeOnly birleşimi: duvar saati, saat dilimi yok'),
};

final _direct = RegExp(r'\bDateTime\s*\.\s*(tryParse|parse)\b');

int countDirect(String source) => _direct.allMatches(source.split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n')).length;

void main() {
  test('tarama doğrudan okumayı bulur, yorumu saymaz', () {
    expect(countDirect('final a = DateTime.parse(x);\nfinal b = s.map(DateTime.tryParse);\n/// DateTime.parse yok\nparseAn(x);'), 2);
  });

  test('canlı katmanda doğrudan DateTime.parse / tryParse yok', () {
    const root = 'lib/data/services/live';
    final found = <String, int>{};
    for (final f in Directory(root).listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final n = countDirect(f.readAsStringSync());
      if (n > 0) found[f.path.replaceAll(r'\', '/').split('$root/').last] = n;
    }
    expect(found, {
      for (final e in _allowed.entries) e.key: e.value.$1,
    }, reason: 'Sunucu anı için parseAn, gün için parseGun kullanın (lib/core/utils/server_time.dart).');
  });
}
