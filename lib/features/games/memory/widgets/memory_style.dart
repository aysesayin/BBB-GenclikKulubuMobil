import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/game_icons.dart';

/// Hafıza Kartları'nın hareket süreleri. "Hareketi azalt"ta (Kolay Mod dahil) hiçbiri oynamaz: son durum hemen çizilir.
abstract final class MemoryMotion {
  /// Kartın yarım dönüşü (kapalı ↔ açık).
  static const flipMs = 250;

  /// Eşleşen çiftin kısa nabzı; ikinci kartın dönüşü bitince başlar. Sonra kart "tamam" görünümüne geçer.
  static const pulseMs = 220;

  static const flip = Duration(milliseconds: flipMs);
  static const match = Duration(milliseconds: flipMs + pulseMs);

  /// Son çift görünsün diye sonuç, son eşleşmeden bu kadar sonra gelir.
  static const settle = Duration(milliseconds: flipMs + pulseMs + 80);
}

/// Kart köşesi.
const memoryCardRadius = 14.0;

/// Sembollerin adları (ekran okuyucu ve kart yüzündeki küçük yazı), [GameIcons.symbols] sırasıyla.
List<String> memorySymbolNames(AppLocalizations l) => [
  l.gameSymbolKoza,
  l.gameSymbolKilicKalkan,
  l.gameSymbolKaragoz,
  l.gameSymbolCami,
  l.gameSymbolTeleferik,
  l.gameSymbolKestane,
];

/// Sembol kartlarının dolguları (iki temada da aynı; üstündeki çizim `onTile`).
List<Color> memorySymbolTiles(AppPalette p) => [p.tile1, p.tile2, p.tile3, p.tile5, p.tile6, p.tile4];

String memorySymbolIcon(int symbol) => GameIcons.symbols[symbol % GameIcons.symbols.length];
