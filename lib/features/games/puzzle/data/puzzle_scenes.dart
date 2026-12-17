/// Bursa Yapbozu'nun uygulamadaki çizimleri: canlıda görselli tesis yoksa ya da fotoğraf yüklenemezse günün resmi
/// bunlardan biri olur. Renkler temadan bağımsız (resmin parçaları her temada aynı görünmeli). Kare, 300×300.
/// 3×3 ve 4×4 bölündüğünde her parçada ayırt edici bir şey olmalı (düz gökyüzü parçası yok); bkz. puzzle_scenes_test.
enum PuzzleScene {
  /// Uludağ: teleferik, yamaç paraşütü, otel, çam ağaçları, yol tabelası.
  mountain(_mountain),

  /// Bursa silueti: Ulu Cami'yi andıran kubbeler, minareler, Tophane Saat Kulesi; gökte bulut, kuşlar, balon.
  city(_city);

  const PuzzleScene(this.svg);

  final String svg;

  /// Güne göre çizim (fotoğraf yoksa herkese aynı gün aynı resim).
  static PuzzleScene ofDay(int dayNumber) => values[dayNumber % values.length];
}

const _ink = '#1E1B2E';

const _mountain =
    '<svg viewBox="0 0 300 300" xmlns="http://www.w3.org/2000/svg">'
    '<rect width="300" height="300" fill="#BFE3EC"/>'
    '<rect width="300" height="110" fill="#9FD3E0"/>'
    '<circle cx="236" cy="58" r="26" fill="#FCD34D"/>'
    '<path d="M14 38a16 10 0 0 1 30-5a12 9 0 0 1 22 9H10a8 6 0 0 1 4-4z" fill="#FFFFFF"/>'
    '<path d="M40 70a14 9 0 0 1 26-4a11 8 0 0 1 18 8H36a8 6 0 0 1 4-4z" fill="#FFFFFF"/>'
    '<path d="M162 36q5-5 10 0q5-5 10 0M186 24q4-4 8 0q4-4 8 0" stroke="$_ink" stroke-width="2" fill="none"/>'
    '<path d="M100 36Q120 14 140 36L134 40Q120 26 106 40z" fill="#E0609A" stroke="$_ink" stroke-width="2"/>'
    '<path d="M106 40L118 58M134 40L122 58" stroke="$_ink" stroke-width="1.5"/>'
    '<rect x="115" y="56" width="10" height="10" rx="3" fill="#F5A800" stroke="$_ink" stroke-width="1.5"/>'
    '<path d="M0 190L70 110L110 140L165 70L230 150L300 105V300H0z" fill="#5B7F95"/>'
    '<path d="M140 98L165 70L190 100L178 95L168 104L156 94z" fill="#FFFFFF"/>'
    '<path d="M52 131L70 110L86 128L75 124L64 132z" fill="#FFFFFF"/>'
    '<path d="M268 123L300 105V118L290 116L281 126z" fill="#FFFFFF"/>'
    '<path d="M238 188l9-26l9 26zM256 180l8-22l8 22zM274 186l9-26l9 26z" fill="#2F6B3A"/>'
    '<path d="M0 232C60 192 110 212 160 198C210 184 250 202 300 188V300H0z" fill="#8CC63F"/>'
    '<path d="M157 164h40l-6-10h-28z" fill="#D4513B" stroke="$_ink" stroke-width="2"/>'
    '<rect x="160" y="164" width="34" height="34" fill="#F3EBDD" stroke="$_ink" stroke-width="2"/>'
    '<path d="M166 170h6v7h-6zM174 170h6v7h-6zM182 170h6v7h-6zM166 183h6v7h-6zM182 183h6v7h-6z" fill="#5B7F95"/>'
    '<path d="M174 198v-13h6v13z" fill="#8B5A2B"/>'
    '<path d="M0 262C70 238 140 264 300 242V300H0z" fill="#5FA036"/>'
    '<path d="M20 250L280 60" stroke="$_ink" stroke-width="2.5"/>'
    '<path d="M90 199v10M200 118v10" stroke="$_ink" stroke-width="2.5"/>'
    '<rect x="77" y="209" width="26" height="20" rx="5" fill="#E0609A" stroke="$_ink" stroke-width="2.5"/>'
    '<rect x="82" y="213" width="16" height="7" rx="2" fill="#FFFFFF"/>'
    '<rect x="187" y="128" width="26" height="20" rx="5" fill="#F5A800" stroke="$_ink" stroke-width="2.5"/>'
    '<rect x="192" y="132" width="16" height="7" rx="2" fill="#FFFFFF"/>'
    '<path d="M24 284l12-34l12 34zM46 290l10-28l10 28zM232 278l12-34l12 34zM256 286l10-28l10 28zM120 292l9-24l9 24z" fill="#2F6B3A"/>'
    '<rect x="95" y="256" width="4" height="30" fill="#8B5A2B"/>'
    '<path d="M84 252h24l5 5l-5 5h-24z" fill="#F5A800" stroke="$_ink" stroke-width="2"/>'
    '<rect x="150" y="262" width="30" height="22" fill="#FFF4DD" stroke="$_ink" stroke-width="2"/>'
    '<path d="M146 263l19-15l19 15z" fill="#D4513B" stroke="$_ink" stroke-width="2"/>'
    '<rect x="161" y="272" width="8" height="12" fill="#8B5A2B"/>'
    '</svg>';

const _city =
    '<svg viewBox="0 0 300 300" xmlns="http://www.w3.org/2000/svg">'
    '<rect width="300" height="300" fill="#FCE5B2"/>'
    '<rect width="300" height="88" fill="#F9C98A"/>'
    '<circle cx="66" cy="74" r="30" fill="#F59E5B"/>'
    '<path d="M112 30a10 7 0 0 1 18-3a8 6 0 0 1 14 6H106a6 4 0 0 1 6-3z" fill="#FFFFFF"/>'
    '<path d="M158 44a14 10 0 0 1 26-6a12 9 0 0 1 22 8H152a8 6 0 0 1 6-2z" fill="#FFFFFF"/>'
    '<path d="M168 20q5-5 10 0q5-5 10 0M190 30q4-4 8 0q4-4 8 0" stroke="$_ink" stroke-width="2" fill="none"/>'
    '<path d="M263 14a15 17 0 0 1 15 17c0 9-8 14-10 19h-10c-2-5-10-10-10-19a15 17 0 0 1 15-17z" fill="#E0609A" stroke="$_ink" stroke-width="2"/>'
    '<path d="M263 14c-6 6-6 30 0 36c6-6 6-30 0-36z" fill="#FCD34D" stroke="$_ink" stroke-width="1.5"/>'
    '<path d="M258 50l1 6M268 50l-1 6" stroke="$_ink" stroke-width="1.5"/>'
    '<rect x="257" y="56" width="12" height="9" rx="2" fill="#8B5A2B" stroke="$_ink" stroke-width="1.5"/>'
    '<path d="M0 150L60 106L120 134L190 80L260 124L300 110V300H0z" fill="#A7C4CF"/>'
    '<path d="M176 92L190 80L204 93L196 90L190 96L183 90z" fill="#FFFFFF"/>'
    '<path d="M0 214C80 200 220 204 300 214V300H0z" fill="#8CC63F"/>'
    '<rect x="44" y="118" width="12" height="104" fill="#F3EBDD" stroke="$_ink" stroke-width="2"/>'
    '<path d="M42 118L50 92L58 118z" fill="#7FB3C0" stroke="$_ink" stroke-width="2"/>'
    '<rect x="40" y="148" width="20" height="5" fill="#F3EBDD" stroke="$_ink" stroke-width="2"/>'
    '<rect x="214" y="118" width="12" height="104" fill="#F3EBDD" stroke="$_ink" stroke-width="2"/>'
    '<path d="M212 118L220 92L228 118z" fill="#7FB3C0" stroke="$_ink" stroke-width="2"/>'
    '<rect x="210" y="148" width="20" height="5" fill="#F3EBDD" stroke="$_ink" stroke-width="2"/>'
    '<path d="M78 180a12 12 0 0 1 24 0M108 180a12 12 0 0 1 24 0M138 180a12 12 0 0 1 24 0M168 180a12 12 0 0 1 24 0" fill="#9FB6C2" stroke="$_ink" stroke-width="2"/>'
    '<rect x="64" y="190" width="142" height="40" fill="#F3EBDD" stroke="$_ink" stroke-width="2"/>'
    '<path d="M64 190a14 13 0 0 1 28 0M92 190a14 13 0 0 1 28 0M120 190a14 13 0 0 1 28 0M148 190a14 13 0 0 1 28 0M176 190a15 13 0 0 1 30 0" fill="#8FA7B5" stroke="$_ink" stroke-width="2"/>'
    '<path d="M78 230v-16a6 6 0 0 1 12 0v16M106 230v-16a6 6 0 0 1 12 0v16M152 230v-16a6 6 0 0 1 12 0v16M180 230v-16a6 6 0 0 1 12 0v16" fill="#5B7F95"/>'
    '<path d="M126 230v-22a9 9 0 0 1 18 0v22z" fill="#8B5A2B" stroke="$_ink" stroke-width="2"/>'
    '<rect x="246" y="150" width="26" height="80" fill="#D9A066" stroke="$_ink" stroke-width="2"/>'
    '<path d="M242 150L259 128L276 150z" fill="#D4513B" stroke="$_ink" stroke-width="2"/>'
    '<circle cx="259" cy="168" r="8" fill="#FFFFFF" stroke="$_ink" stroke-width="2"/>'
    '<path d="M259 163v5h4" stroke="$_ink" stroke-width="2" fill="none"/>'
    '<circle cx="20" cy="236" r="16" fill="#2F6B3A"/><circle cx="36" cy="246" r="12" fill="#3E8A4A"/>'
    '<circle cx="236" cy="246" r="14" fill="#2F6B3A"/><circle cx="286" cy="240" r="16" fill="#3E8A4A"/>'
    '<path d="M0 262C90 248 210 252 300 262V300H0z" fill="#5FA036"/>'
    '<path d="M110 300C120 280 180 280 190 300z" fill="#E8D8B6"/>'
    '</svg>';
